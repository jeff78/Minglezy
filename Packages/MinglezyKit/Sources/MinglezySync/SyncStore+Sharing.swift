import Foundation
import GRDB
import MinglezyCore

/// La part du magasin qui sait ce qui est partagé (décision D113). Rien ici ne connaît CloudKit.
extension SyncStore {
    /// Les champs d'un élément qui sont à chacun, et ne vont donc jamais chez le propriétaire quand l'élément est reçu : le favori,
    /// le rappel d'une tâche, l'épingle d'un dossier. Le rangement l'est aussi pour la racine d'un partage (le dossier où le
    /// propriétaire l'a mise ne dit rien ici), mais pas pour ce qui est dans un dossier partagé : c'est la structure.
    static func personalFields(_ kind: SyncKind, structural: Bool) -> [String] {
        switch kind {
        case .note: ["isFavorite"] + (structural ? [] : ["spaceId"])
        case .task: ["isFavorite", "reminderAt", "extraReminders"] + (structural ? [] : ["spaceId"])
        case .space: ["isPinned"] + (structural ? [] : ["parentId"])
        default: []
        }
    }

    static func without(_ names: [String], _ fields: SyncFields) -> SyncFields {
        fields.filter { !names.contains($0.key) }
    }

    // MARK: - D'où vient un élément

    /// Le partage dont fait partie l'élément : le sien, ou celui de son dossier.
    static func shareInfo(of key: RecordKey, in db: Database) throws -> ShareInfo? {
        switch key.kind {
        case .note: try ShareResolver.info(forNote: key.id, in: db)
        case .task: try ShareResolver.info(forTask: key.id, in: db)
        case .space: try ShareResolver.info(forSpace: key.id, in: db)
        case .attachment: try ShareResolver.info(forAttachment: key.id, in: db)
        default: nil
        }
    }

    /// Vrai si l'élément appartient à quelqu'un d'autre : son partage est reçu, ou le serveur l'a donné d'une autre zone.
    static func isReceived(_ key: RecordKey, in db: Database) throws -> Bool {
        if try shareInfo(of: key, in: db)?.isReceived == true { return true }
        return try knownOrigin(of: key, in: db) != nil
    }

    private static func knownOrigin(of key: RecordKey, in db: Database) throws -> String? {
        try String.fetchOne(
            db,
            sql: "SELECT origin FROM syncRecord WHERE kind = ? AND recordId = ?",
            arguments: [key.kind.rawValue, key.id]
        )
    }

    /// La zone d'où vient l'élément, ou `nil` s'il est dans celle de l'utilisateur. La dernière version vue du serveur le sait
    /// (c'est le seul moyen pour une suppression), sinon le partage dont il fait partie.
    static func origin(of key: RecordKey, in db: Database) throws -> String? {
        if let known = try knownOrigin(of: key, in: db) { return known }
        let info = try shareInfo(of: key, in: db)
        return info?.isReceived == true ? info?.origin : nil
    }

    /// Vrai si l'élément est dans un dossier partagé (sa place fait partie de ce qui est partagé), faux pour la racine d'un partage.
    static func isStructural(_ key: RecordKey, in db: Database) throws -> Bool {
        guard let info = try shareInfo(of: key, in: db) else { return false }
        return info.itemId != key.id && info.kind == ShareInfo.spaceKind
    }

    /// La zone de chaque élément qui n'est pas dans celle de l'utilisateur. Les autres n'y sont pas.
    public func origins(of keys: [RecordKey]) async throws -> [UUID: String] {
        try await database.reader.read { db in
            var result: [UUID: String] = [:]
            for key in keys {
                if let origin = try Self.origin(of: key, in: db) { result[key.id] = origin }
            }
            return result
        }
    }

    // MARK: - L'état d'un partage

    private static func snapshotKey(_ token: String) -> String { "share:\(token)" }

    private static func loadSnapshot(_ token: String, in db: Database) throws -> ShareSnapshot? {
        guard
            let data = try Data.fetchOne(db, sql: "SELECT value FROM syncMeta WHERE key = ?", arguments: [snapshotKey(token)])
        else { return nil }
        return try? JSONDecoder().decode(ShareSnapshot.self, from: data)
    }

    /// Met à jour l'état de partage d'une note ou d'un dossier qui vient d'être reçu ou envoyé, quand c'est la racine d'un partage.
    static func rootShare(from record: SyncRecord, in db: Database) throws {
        let id = record.key.id
        let kind = record.key.kind == .space ? ShareInfo.spaceKind : ShareInfo.noteKind
        let existing = try ShareInfo.fetchOne(db, key: id)

        guard let token = record.shareToken else {
            // Sans référence au partage : un élément à soi qui n'est pas ou plus partagé, ou un élément reçu qui est dans un
            // dossier partagé et n'est donc pas une racine.
            if record.origin == nil, existing?.role == .owner { _ = try ShareInfo.deleteOne(db, key: id) }
            return
        }
        let snapshot = try loadSnapshot(token, in: db)
        var info = existing ?? ShareInfo(itemId: id, kind: kind, role: record.origin == nil ? .owner : .readOnly, origin: record.origin)
        info.kind = kind
        info.origin = record.origin
        info.shareToken = token
        if let snapshot {
            info.role = record.origin == nil ? .owner : snapshot.role
            info.participants = snapshot.participants
        }
        try info.save(db)
    }

    /// Le transport décrit un partage : on le retient, et on met à jour la racine concernée, qu'elle soit déjà là ou non.
    public func applyShare(_ snapshot: ShareSnapshot) async throws {
        try await database.writer.write { db in
            let data = try JSONEncoder().encode(snapshot)
            try db.execute(
                sql: "INSERT OR REPLACE INTO syncMeta (key, value) VALUES (?, ?)",
                arguments: [Self.snapshotKey(snapshot.token), data]
            )
            for var info in try ShareInfo.filter(Column("shareToken") == snapshot.token).fetchAll(db) {
                info.role = info.isReceived ? snapshot.role : .owner
                info.participants = snapshot.participants
                try info.save(db)
            }
        }
    }

    // MARK: - Un accès qui disparaît

    /// Retire ce qui vient d'un partage : la racine, et pour un dossier ses sous-dossiers, ses notes, ses tâches et leurs pièces
    /// jointes. Rien n'est envoyé au serveur : ce n'est pas à l'utilisateur. Renvoie les fichiers à effacer et les tâches à éteindre.
    private static func purgeReceivedRoot(_ info: ShareInfo, in db: Database) throws -> (files: [UUID], tasks: [TaskItem]) {
        var files: [UUID] = []
        var tasks: [TaskItem] = []
        var gone: [UUID] = []
        if info.kind == ShareInfo.spaceKind {
            let spaceIds = [info.itemId] + (try UUID.fetchAll(db, sql: "SELECT id FROM space WHERE parentId = ?", arguments: [info.itemId]))
            for spaceId in spaceIds {
                for noteId in try UUID.fetchAll(db, sql: "SELECT id FROM note WHERE spaceId = ?", arguments: [spaceId]) {
                    files += try purgeNote(noteId, in: db)
                    gone.append(noteId)
                }
                for var task in try TaskItem.filter(Column("spaceId") == spaceId).fetchAll(db) {
                    _ = try TaskItem.deleteOne(db, key: task.id)
                    task.deletedAt = .now
                    tasks.append(task)
                    gone.append(task.id)
                }
            }
            for spaceId in spaceIds {
                _ = try Space.deleteOne(db, key: spaceId)
                gone.append(spaceId)
            }
        } else {
            files += try purgeNote(info.itemId, in: db)
            gone.append(info.itemId)
        }
        gone.append(info.itemId)
        for id in gone {
            // Les déclencheurs ont demandé une suppression au serveur : elle n'est pas à nous, et la zone n'est pas la nôtre.
            try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM syncRecord WHERE recordId = ?", arguments: [id])
            try db.execute(sql: "DELETE FROM shareInfo WHERE itemId = ?", arguments: [id])
        }
        return (files, tasks)
    }

    /// Retire une note et ses pièces jointes. Renvoie les fichiers à effacer.
    private static func purgeNote(_ id: UUID, in db: Database) throws -> [UUID] {
        let attachmentIds = try UUID.fetchAll(db, sql: "SELECT id FROM attachment WHERE noteId = ?", arguments: [id])
        try db.execute(sql: "DELETE FROM attachment WHERE noteId = ?", arguments: [id])
        try db.execute(sql: "DELETE FROM note WHERE id = ?", arguments: [id])
        for gone in attachmentIds + [id] {
            try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ?", arguments: [gone])
            try db.execute(sql: "DELETE FROM syncRecord WHERE recordId = ?", arguments: [gone])
        }
        try db.execute(sql: "DELETE FROM shareInfo WHERE itemId = ?", arguments: [id])
        return attachmentIds
    }

    /// Retire un élément reçu que quelqu'un a supprimé. Un dossier racine part avec tout son contenu.
    static func purgeReceivedItem(_ key: RecordKey, in db: Database) throws -> (files: [UUID], tasks: [TaskItem]) {
        switch key.kind {
        case .note:
            return (try purgeNote(key.id, in: db), [])
        case .task:
            guard var task = try TaskItem.fetchOne(db, key: key.id) else { return ([], []) }
            _ = try TaskItem.deleteOne(db, key: key.id)
            try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ?", arguments: [key.id])
            try db.execute(sql: "DELETE FROM syncRecord WHERE recordId = ?", arguments: [key.id])
            task.deletedAt = .now
            return ([], [task])
        case .space:
            if let root = try ShareInfo.fetchOne(db, key: key.id) { return try purgeReceivedRoot(root, in: db) }
            return ([], [])
        default:
            return ([], [])
        }
    }

    /// Le partage n'existe plus (le propriétaire l'a arrêté, nous a retiré, ou nous l'avons quitté). Ce qui était reçu disparaît de
    /// cet iPhone sans rien envoyer au serveur. Ce qui est à soi redevient simplement non partagé.
    public func removeShare(token: String) async throws {
        let (files, tasks) = try await database.writer.write { db -> ([UUID], [TaskItem]) in
            try db.execute(sql: "DELETE FROM syncMeta WHERE key = ?", arguments: [Self.snapshotKey(token)])
            var files: [UUID] = []
            var tasks: [TaskItem] = []
            for info in try ShareInfo.filter(Column("shareToken") == token).fetchAll(db) {
                if info.isReceived {
                    let purged = try Self.purgeReceivedRoot(info, in: db)
                    files += purged.files
                    tasks += purged.tasks
                } else {
                    _ = try ShareInfo.deleteOne(db, key: info.itemId)
                }
            }
            return (files, tasks)
        }
        files.forEach { attachments.remove(id: $0) }
        for task in tasks { await reminders.sync(task) }
    }

    /// Tout ce qui vient de cette zone disparaît (la zone du propriétaire a été retirée de notre base partagée), ou, sans zone,
    /// tout ce qui vient d'autres personnes (changement de compte).
    public func removeReceived(origin: String? = nil) async throws {
        let (files, tasks) = try await database.writer.write { db -> ([UUID], [TaskItem]) in
            var files: [UUID] = []
            var tasks: [TaskItem] = []
            let request = ShareInfo.filter(Column("role") != ShareRole.owner.rawValue)
            for info in try (origin.map { request.filter(Column("origin") == $0) } ?? request).fetchAll(db) {
                let purged = try Self.purgeReceivedRoot(info, in: db)
                files += purged.files
                tasks += purged.tasks
            }
            return (files, tasks)
        }
        files.forEach { attachments.remove(id: $0) }
        for task in tasks { await reminders.sync(task) }
    }

    /// Un élément reçu modifié seulement dans ses champs personnels (rangement, favori, rappel) n'a rien à envoyer à son propriétaire :
    /// on retire sa demande d'envoi. Sinon chaque favori ferait croire aux autres que l'élément a été modifié.
    public func dropUnchangedReceivedSaves() async throws {
        try await database.writer.write { db in
            // Sans rien de reçu d'une autre personne, il n'y a rien à retirer : on évite de parcourir toute la file à chaque
            // écriture, ce qui ralentissait l'envoi initial de 10 000 éléments (D147).
            let hasReceived =
                try Bool.fetchOne(
                    db,
                    sql: "SELECT EXISTS (SELECT 1 FROM shareInfo WHERE origin IS NOT NULL) OR EXISTS (SELECT 1 FROM syncRecord WHERE origin IS NOT NULL)"
                ) ?? false
            guard hasReceived else { return }
            let rows = try Row.fetchAll(
                db,
                sql: "SELECT kind, recordId FROM syncPending WHERE operation = 'save' AND kind IN ('note', 'task', 'space')"
            )
            for row in rows {
                let kindName: String = row["kind"]
                let id: UUID = row["recordId"]
                guard let kind = SyncKind(rawValue: kindName) else { continue }
                let key = RecordKey(kind, id)
                guard try Self.isReceived(key, in: db), let fields = try Self.loadFields(key, in: db),
                    let base = try Self.loadBase(key, in: db)
                else { continue }
                let personal = Self.personalFields(kind, structural: try Self.isStructural(key, in: db))
                if Self.without(personal, fields.compact) == Self.without(personal, base) {
                    try Self.removePending(key, operation: .save, in: db)
                }
            }
        }
    }

    // MARK: - Pour la couche de transport

    /// Le partage dont fait partie une note ou un dossier, et d'où il vient.
    public func shareDetails(forNote id: UUID) async throws -> ShareInfo? {
        try await database.reader.read { db in try ShareResolver.info(forNote: id, in: db) }
    }

    public func shareDetails(forSpace id: UUID) async throws -> ShareInfo? {
        try await database.reader.read { db in try ShareResolver.info(forSpace: id, in: db) }
    }

    /// Ce qui est dans le partage d'une note ou d'un dossier doit être renvoyé : tout doit porter son lien `parent` pour y entrer.
    public func queueHierarchy(ofNote id: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(
                sql: "INSERT OR REPLACE INTO syncPending (kind, recordId, operation) SELECT 'attachment', id, 'save' FROM attachment WHERE noteId = ?",
                arguments: [id]
            )
        }
    }

    public func queueHierarchy(ofSpace id: UUID) async throws {
        try await database.writer.write { db in
            let spaceIds = [id] + (try UUID.fetchAll(db, sql: "SELECT id FROM space WHERE parentId = ?", arguments: [id]))
            for spaceId in spaceIds {
                if spaceId != id {
                    try db.execute(sql: "INSERT OR REPLACE INTO syncPending (kind, recordId, operation) VALUES ('space', ?, 'save')", arguments: [spaceId])
                }
                try db.execute(
                    sql: "INSERT OR REPLACE INTO syncPending (kind, recordId, operation) SELECT 'note', id, 'save' FROM note WHERE spaceId = ?",
                    arguments: [spaceId]
                )
                try db.execute(
                    sql: "INSERT OR REPLACE INTO syncPending (kind, recordId, operation) SELECT 'task', id, 'save' FROM task WHERE spaceId = ?",
                    arguments: [spaceId]
                )
                try db.execute(
                    sql: """
                        INSERT OR REPLACE INTO syncPending (kind, recordId, operation)
                        SELECT 'attachment', id, 'save' FROM attachment WHERE noteId IN (SELECT id FROM note WHERE spaceId = ?)
                        """,
                    arguments: [spaceId]
                )
            }
        }
    }

    /// Une modification que le serveur a refusée faute de droit d'écriture ne sera pas renvoyée.
    public func dropPending(id: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ?", arguments: [id])
        }
    }

    // MARK: - Activité

    /// Les mentions d'une note : l'identifiant de la personne et le paragraphe où elle est mentionnée.
    private static func mentions(in blocks: [NoteBlock]) -> [String] {
        blocks.flatMap { block in block.spans.compactMap { $0.mention.map { "\($0)\u{1F}\(block.text)" } } }
    }

    /// Garde la version d'une note partagée qui vient d'arriver (D129), avec le nom de la personne qui l'a écrite. Une modification de
    /// l'utilisateur sur un autre de ses appareils est la sienne. Sans effet pour une note qui n'est pas partagée, ou si seul ce qui
    /// est personnel a changé.
    static func recordVersion(of key: RecordKey, by modifier: String?, before: SyncFields?, after: SyncFields, in db: Database) throws {
        guard let info = try shareInfo(of: key, in: db) else { return }
        let title = after.text("title") ?? ""
        let blocks = after.text("blocks") ?? "[]"
        guard before == nil || before?.text("title") != title || before?.text("blocks") != blocks else { return }
        let me = info.participants.first(where: \.isCurrentUser)?.id
        let person = modifier.flatMap { $0 == me ? nil : $0 }
        let name = person.flatMap { id in info.participants.first { $0.id == id }?.name } ?? (person == nil ? nil : "Quelqu'un")
        let previous = before.map {
            NoteVersions.Content(title: $0.text("title") ?? "", blocks: $0.text("blocks") ?? "[]", at: $0.date("updatedAt") ?? .now)
        }
        try NoteVersions.record(
            noteId: key.id,
            content: NoteVersions.Content(title: title, blocks: blocks, at: after.date("updatedAt") ?? .now),
            personId: person,
            personName: name,
            previous: previous,
            in: db
        )
    }

    /// Ce qu'une autre personne vient de faire à un élément partagé, ou `nil` si ce n'est pas une modification d'une autre personne,
    /// si elle n'a touché qu'à ce qui est personnel, ou si on ne sait pas qui est qui.
    static func activity(
        of key: RecordKey,
        by modifier: String?,
        before: SyncFields?,
        after: SyncFields,
        personal: [String],
        in db: Database
    ) throws -> ShareActivity? {
        guard [.note, .task, .space].contains(key.kind), let modifier, let info = try shareInfo(of: key, in: db) else { return nil }
        let people = info.participants
        // Sans la liste des personnes, on ne peut pas dire si le changement vient de l'utilisateur sur un autre appareil.
        guard !people.isEmpty, let me = people.first(where: \.isCurrentUser), modifier != me.id else { return nil }
        let name = people.first { $0.id == modifier }?.name ?? "Quelqu'un"
        // Un élément qui arrive pour la première fois est « ajouté » seulement s'il est récent : à l'acceptation d'une invitation, tout
        // ce que le partage contenait déjà arrive d'un coup, et ce n'est pas l'activité du moment.
        if before == nil, let created = after.date("createdAt"), Date.now.timeIntervalSince(created) > 600 { return nil }

        if let before, without(personal, before.filter { $0.key != "updatedAt" }) == without(personal, after.filter { $0.key != "updatedAt" }) {
            return nil
        }
        let trashedNow = after["deletedAt"] != nil && before?["deletedAt"] == nil
        var action = ShareAction.edited
        var highlights: [String] = []
        var title = ""
        switch key.kind {
        case .note:
            let blocks = NoteContent.decode(after.text("blocks") ?? "[]")
            title = NoteContent.suggestedTitle(title: after.text("title") ?? "", plainText: NoteContent.plainText(of: blocks)) ?? ""
            if before == nil {
                action = .created
            } else if trashedNow {
                action = .deleted
            } else if before?.text("title") == after.text("title"), before?.text("blocks") == after.text("blocks") {
                return nil
            } else {
                let oldTexts = Set(NoteContent.decode(before?.text("blocks") ?? "[]").map(\.text))
                highlights = Array(blocks.map(\.text).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty && !oldTexts.contains($0) }.prefix(20))
            }
            // Une mention de l'utilisateur qui n'y était pas : c'est plus important qu'une simple modification (jalon 5).
            if !trashedNow {
                let old = Set(Self.mentions(in: NoteContent.decode(before?.text("blocks") ?? "[]")))
                let added = Set(Self.mentions(in: blocks)).subtracting(old)
                if added.contains(where: { $0.hasPrefix(me.id + "\u{1F}") }) { action = .mentioned }
            }
        case .task:
            title = after.text("title") ?? ""
            let wasDone = before?.text("status") == "done"
            let isDone = after.text("status") == "done"
            if before == nil { action = .created } else if trashedNow { action = .deleted } else if !wasDone && isDone {
                action = .completed
            } else if wasDone && !isDone {
                action = .reopened
            }
        case .space:
            title = after.text("name") ?? ""
            if before == nil { action = .created } else if trashedNow { action = .deleted }
        default:
            return nil
        }
        return ShareActivity(
            itemId: key.id,
            itemKind: key.kind.rawValue,
            rootId: info.itemId,
            personId: modifier,
            personName: name,
            action: action,
            title: title,
            highlights: highlights
        )
    }
}
