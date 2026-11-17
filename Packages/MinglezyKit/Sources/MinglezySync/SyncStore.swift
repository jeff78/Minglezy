import Foundation
import GRDB
import MinglezyCore

/// Ce qui s'est passé en appliquant des changements venus d'iCloud.
public struct ApplyReport: Sendable, Equatable {
    /// Les éléments créés ou mis à jour ici.
    public var saved: [RecordKey] = []
    /// Les éléments supprimés ici.
    public var deleted: [RecordKey] = []
    /// Les copies de notes créées pour ne perdre aucune des deux versions.
    public var conflictCopies: [UUID] = []
    /// Les fichiers des pièces jointes d'une note reçue qui vient de disparaître, à effacer.
    var purgedFiles: [UUID] = []
    /// Ce que d'autres personnes ont fait dans ce qui est partagé, à signaler à l'utilisateur (décision D113, jalon 4).
    public var activities: [ShareActivity] = []

    public init() {}
}

/// Le lien entre la base locale et le serveur, sans rien savoir de CloudKit.
///
/// Les écritures locales laissent une trace dans `syncPending` (déclencheurs SQL). Ce magasin dit quoi envoyer,
/// retient ce que le serveur a accepté (la dernière version synchronisée, ancêtre commun des fusions)
/// et applique les changements venus d'ailleurs en fusionnant avec les modifications locales non envoyées.
public final class SyncStore: Sendable {
    let database: AppDatabase
    let attachments: AttachmentStore
    let reminders: any ReminderScheduling

    public init(
        database: AppDatabase,
        attachments: AttachmentStore,
        reminders: any ReminderScheduling = NoReminderScheduler()
    ) {
        self.database = database
        self.attachments = attachments
        self.reminders = reminders
    }

    // MARK: - Ce qui reste à envoyer

    public func pendingChanges() async throws -> [PendingChange] {
        try await database.reader.read { db in try Self.fetchPending(db) }
    }

    /// La file des changements à envoyer, remise à jour à chaque écriture locale.
    public func observePendingChanges() -> AsyncValueObservation<[PendingChange]> {
        ValueObservation
            .tracking { db in try Self.fetchPending(db) }
            .values(in: database.reader)
    }

    /// Les éléments à envoyer, tels qu'ils sont maintenant. Un élément disparu, ou une image dont le fichier
    /// manque, n'est pas dans le résultat : il n'y a rien à envoyer.
    public func outgoing(_ keys: [RecordKey]) async throws -> [RecordKey: SyncRecord] {
        try await database.reader.read { db in
            var result: [RecordKey: SyncRecord] = [:]
            for key in keys {
                guard var fields = try Self.loadFields(key, in: db) else { continue }
                let origin = try Self.origin(of: key, in: db)
                // Rangement, favori et rappel sont personnels : un élément reçu ne les envoie jamais à son propriétaire (décision D113).
                if origin != nil {
                    let base = try Self.loadBase(key, in: db)
                    let structural = try Self.isStructural(key, in: db)
                    for name in Self.personalFields(key.kind, structural: structural) { fields[name] = base?[name] }
                }
                var assetURL: URL?
                if key.kind == .attachment {
                    guard self.attachments.fileExists(id: key.id) else { continue }
                    // Un fichier trop gros pour iCloud reste sur cet iPhone : sa fiche part, pas son contenu (décision D83).
                    if (self.attachments.byteCount(for: key.id) ?? 0) <= AttachmentLimits.maximumSyncBytes {
                        assetURL = self.attachments.fileURL(for: key.id)
                    }
                }
                let systemFields = try Data.fetchOne(
                    db,
                    sql: "SELECT systemFields FROM syncRecord WHERE kind = ? AND recordId = ?",
                    arguments: [key.kind.rawValue, key.id]
                )
                result[key] = SyncRecord(key: key, fields: fields, assetURL: assetURL, systemFields: systemFields, origin: origin)
            }
            return result
        }
    }

    // MARK: - Accusés de réception

    /// Le serveur a accepté ces versions. Elles deviennent la dernière version synchronisée.
    /// Un élément modifié depuis l'envoi reste dans la file.
    public func didSave(_ records: [SyncRecord]) async throws {
        let (files, tasks) = try await database.writer.write { db -> ([UUID], [TaskItem]) in
            var files: [UUID] = []
            var tasks: [TaskItem] = []
            for record in records {
                try Self.storeBase(of: record, in: db)
                let local = try Self.loadFields(record.key, in: db)
                if local == nil || local == record.fields {
                    try Self.removePending(record.key, operation: .save, in: db)
                }
                // Une note ou une tâche d'un dossier partagé que l'utilisateur vient de supprimer : le serveur l'a, les autres la
                // perdent, et elle ne reste pas dans sa corbeille, d'où elle reviendrait chez tout le monde en la restaurant.
                if record.origin != nil, record.fields["deletedAt"] != nil, local == record.fields {
                    let purged = try Self.purgeReceivedItem(record.key, in: db)
                    files += purged.files
                    tasks += purged.tasks
                }
            }
            return (files, tasks)
        }
        files.forEach { attachments.remove(id: $0) }
        for task in tasks { await reminders.sync(task) }
    }

    /// Le serveur a supprimé ces éléments.
    public func didDelete(_ keys: [RecordKey]) async throws {
        try await database.writer.write { db in
            for key in keys {
                try Self.removeBase(key, in: db)
                try Self.removePending(key, operation: .delete, in: db)
            }
        }
    }

    /// Le serveur a supprimé les éléments portant ces identifiants. CloudKit ne rappelle pas leur sorte,
    /// on la retrouve dans la file des suppressions à envoyer.
    public func didDelete(recordIds: Set<UUID>) async throws {
        try await database.writer.write { db in
            for id in recordIds {
                try db.execute(sql: "DELETE FROM syncRecord WHERE recordId = ?", arguments: [id])
                try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ? AND operation = 'delete'", arguments: [id])
            }
        }
    }

    /// Vrai si le serveur a déjà eu cet élément : on garde alors sa dernière version synchronisée.
    /// Une zone qui l'a contenu et qui a disparu a été effacée, elle n'est pas simplement à créer.
    public func hasServerRecord(id: UUID) async throws -> Bool {
        try await database.reader.read { db in
            try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM syncRecord WHERE recordId = ?)", arguments: [id]) ?? false
        }
    }

    /// Le serveur n'a plus cet élément : on oublie ses métadonnées pour le renvoyer comme neuf.
    public func forgetServerRecord(id: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(sql: "DELETE FROM syncRecord WHERE recordId = ?", arguments: [id])
        }
    }

    // MARK: - Ce qui vient d'iCloud

    /// Applique des changements venus du serveur. Un élément modifié ici et pas encore envoyé est fusionné
    /// champ par champ, et part à nouveau si le résultat diffère du serveur.
    @discardableResult
    public func apply(saves: [SyncRecord], deletions: [RecordKey] = []) async throws -> ApplyReport {
        // Les fichiers d'abord : une pièce jointe sans fichier ne servirait à rien.
        for record in saves where record.key.kind == .attachment {
            if let url = record.assetURL, FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
                let fileExtension = record.fields.text("localFileName")
                    .flatMap { AttachmentStore.extensionOfStoredName($0, id: record.key.id) } ?? "jpg"
                try attachments.adopt(fileAt: url, id: record.key.id, fileExtension: fileExtension, move: false)
            }
        }

        let (report, tasks) = try await database.writer.write { db in
            var report = ApplyReport()
            var tasks: [TaskItem] = []
            for record in saves {
                try self.applyOne(record, in: db, report: &report, tasks: &tasks)
            }
            for key in deletions {
                try self.applyDeletion(key, in: db, report: &report, tasks: &tasks)
            }
            return (report, tasks)
        }

        for key in report.deleted where key.kind == .attachment {
            attachments.remove(id: key.id)
        }
        report.purgedFiles.forEach { attachments.remove(id: $0) }
        for task in tasks {
            await reminders.sync(task)
        }
        return report
    }

    private func applyOne(_ remote: SyncRecord, in db: Database, report: inout ApplyReport, tasks: inout [TaskItem]) throws {
        let key = remote.key
        // Ce qui vient d'une zone partagée est écrit par une autre personne, qui peut envoyer n'importe quoi (D147) :
        // seulement des notes, tâches, dossiers et pièces jointes, et jamais par-dessus un élément à soi qui a le même numéro.
        if remote.origin != nil {
            guard [.note, .task, .space, .attachment].contains(key.kind) else { return }
            if try Self.loadFields(key, in: db) != nil, try !Self.isReceived(key, in: db) { return }
        }
        let pending = try Self.pendingOperation(key, in: db)
        // Supprimé ici pour de bon : la suppression part au serveur, on ne ressuscite rien.
        if pending == .delete { return }

        let local = try Self.loadFields(key, in: db)
        var result = remote.fields
        var needsUpload = false
        // Un élément qui vient d'une autre personne : son rangement, son favori et son rappel restent à soi (décision D113).
        var received = false
        var structural = false
        if [.note, .task, .space].contains(key.kind) {
            received = try remote.origin != nil || Self.isReceived(key, in: db)
            // La racine d'un partage porte sa référence `share` : son rangement est celui du propriétaire, pas le nôtre.
            // Ce qui est dedans fait partie de la structure partagée.
            structural = remote.shareToken == nil
        }
        let personal = received ? Self.personalFields(key.kind, structural: structural) : []

        if let local, pending == .save {
            let base = try Self.loadBase(key, in: db)
            let outcome = SyncMerge.merge(
                kind: key.kind, base: base, local: local, remote: remote.fields,
                baseBlocks: key.kind == .note ? try Self.loadBaseBlocks(key, in: db) : nil
            )
            result = outcome.fields
            needsUpload = Self.without(personal, result) != Self.without(personal, remote.fields)
            if outcome.hasContentConflict {
                let copy = try makeConflictCopy(ofNoteWith: local, in: db)
                report.conflictCopies.append(copy)
            }
        }
        for name in personal { result[name] = local?[name] }

        if local != result {
            try writeRow(key, fields: result, in: db)
        }
        try Self.storeBase(
            of: SyncRecord(key: key, fields: remote.fields, systemFields: remote.systemFields, origin: remote.origin),
            in: db
        )
        if key.kind == .note || key.kind == .space { try Self.rootShare(from: remote, in: db) }
        if key.kind == .note, local != result { try Self.recordVersion(of: key, by: remote.modifiedBy, before: local, after: result, in: db) }
        if let activity = try Self.activity(of: key, by: remote.modifiedBy, before: local, after: result, personal: personal, in: db) {
            try activity.insert(db)
            report.activities.append(activity)
        }
        // Quelqu'un a supprimé l'élément : il disparaît chez tout le monde, il ne va pas dans la corbeille des autres. Un dossier
        // reçu part avec tout ce qu'il contient. Un sous-dossier supprimé reste, comme une corbeille : il est au propriétaire.
        if received, result["deletedAt"] != nil, key.kind != .space || !structural {
            let purged = try Self.purgeReceivedItem(key, in: db)
            report.purgedFiles += purged.files
            tasks += purged.tasks
            report.deleted.append(key)
            return
        }
        if !needsUpload {
            try Self.removePending(key, operation: .save, in: db)
        }
        report.saved.append(key)
        if key.kind == .task { tasks.append(SyncCodec.task(id: key.id, fields: result)) }
    }

    private func applyDeletion(_ key: RecordKey, in db: Database, report: inout ApplyReport, tasks: inout [TaskItem]) throws {
        // Modifié ici depuis la dernière synchronisation : on le garde et il repart au serveur.
        if try Self.pendingOperation(key, in: db) == .save {
            try Self.removeBase(key, in: db)
            return
        }
        try deleteRow(key, in: db)
        if key.kind == .note || key.kind == .space { _ = try ShareInfo.deleteOne(db, key: key.id) }
        try Self.removeBase(key, in: db)
        // La suppression vient du serveur : inutile de la lui renvoyer.
        try Self.removePending(key, operation: .delete, in: db)
        report.deleted.append(key)
        if key.kind == .task {
            var gone = TaskItem(id: key.id)
            gone.deletedAt = .now
            tasks.append(gone)
        }
    }

    /// Garde la version locale d'une note dont le contenu a changé des deux côtés, sous un nouvel identifiant.
    private func makeConflictCopy(ofNoteWith fields: SyncFields, in db: Database) throws -> UUID {
        let local = SyncCodec.note(id: UUID(), fields: fields)
        return try NoteRepository.insertConflictCopy(of: local, attachments: attachments, in: db).id
    }

    // MARK: - Remises à zéro

    /// Remet tous les éléments dans la file d'envoi, par exemple après un changement de compte iCloud.
    public func markEverythingPending() async throws {
        try await database.writer.write { db in
            for table in ["note", "task", "space", "attachment", "smartFolder", "smartTaskList", "noteLock"] {
                try db.execute(
                    sql: "INSERT OR REPLACE INTO syncPending (kind, recordId, operation) SELECT '\(table)', id, 'save' FROM \(table)"
                )
            }
            // Ce qui est à quelqu'un d'autre ne part jamais dans la zone de l'utilisateur (décision D113).
            for row in try Row.fetchAll(db, sql: "SELECT kind, recordId FROM syncPending WHERE kind IN ('note', 'task', 'space', 'attachment')") {
                let kindName: String = row["kind"]
                let id: UUID = row["recordId"]
                if let kind = SyncKind(rawValue: kindName), try Self.isReceived(RecordKey(kind, id), in: db) {
                    try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ?", arguments: [id])
                }
            }
            // Ce que le serveur n'a plus ne se supprime pas.
            try db.execute(sql: "DELETE FROM syncPending WHERE operation = 'delete'")
        }
    }

    /// Oublie ce qu'on sait du serveur : dernières versions vues et métadonnées.
    public func forgetServerState() async throws {
        try await database.writer.write { db in
            try db.execute(sql: "DELETE FROM syncRecord")
        }
    }

    // MARK: - Réglages de la synchronisation

    public func meta(_ key: String) async throws -> Data? {
        try await database.reader.read { db in
            try Data.fetchOne(db, sql: "SELECT value FROM syncMeta WHERE key = ?", arguments: [key])
        }
    }

    public func setMeta(_ key: String, _ value: Data?) async throws {
        try await database.writer.write { db in
            if let value {
                try db.execute(sql: "INSERT OR REPLACE INTO syncMeta (key, value) VALUES (?, ?)", arguments: [key, value])
            } else {
                try db.execute(sql: "DELETE FROM syncMeta WHERE key = ?", arguments: [key])
            }
        }
    }

    // MARK: - Heure du serveur (D180)

    /// Retient la plus récente des dates que le serveur a données à ces éléments : la purge de la corbeille ne la dépasse pas.
    public func recordServerClock(from dates: [Date]) async throws {
        guard let latest = dates.max() else { return }
        try await database.writer.write { db in try ServerClock.record(latest, in: db) }
    }

    /// Oublie l'heure du serveur, quand la synchronisation s'arrête ou repart de zéro.
    public func forgetServerClock() async throws {
        try await database.writer.write { db in try ServerClock.forget(in: db) }
    }
}

// MARK: - Accès à la base

extension SyncStore {
    private static func fetchPending(_ db: Database) throws -> [PendingChange] {
        try Row.fetchAll(db, sql: "SELECT kind, recordId, operation FROM syncPending ORDER BY rowid").compactMap { row in
            let kindName: String = row["kind"]
            let operationName: String = row["operation"]
            let id: UUID = row["recordId"]
            guard let kind = SyncKind(rawValue: kindName), let operation = PendingChange.Operation(rawValue: operationName) else {
                return nil
            }
            return PendingChange(key: RecordKey(kind, id), operation: operation)
        }
    }

    static func pendingOperation(_ key: RecordKey, in db: Database) throws -> PendingChange.Operation? {
        let name = try String.fetchOne(
            db,
            sql: "SELECT operation FROM syncPending WHERE kind = ? AND recordId = ?",
            arguments: [key.kind.rawValue, key.id]
        )
        return name.flatMap(PendingChange.Operation.init(rawValue:))
    }

    static func removePending(_ key: RecordKey, operation: PendingChange.Operation, in db: Database) throws {
        try db.execute(
            sql: "DELETE FROM syncPending WHERE kind = ? AND recordId = ? AND operation = ?",
            arguments: [key.kind.rawValue, key.id, operation.rawValue]
        )
    }

    /// La dernière version synchronisée, sous forme compacte.
    static func loadBase(_ key: RecordKey, in db: Database) throws -> SyncFields? {
        guard
            let json = try String.fetchOne(
                db,
                sql: "SELECT base FROM syncRecord WHERE kind = ? AND recordId = ?",
                arguments: [key.kind.rawValue, key.id]
            )
        else { return nil }
        return try? JSONDecoder().decode(SyncFields.self, from: Data(json.utf8))
    }

    private static func storeBase(of record: SyncRecord, in db: Database) throws {
        let json = try JSONEncoder().encode(record.fields.compact)
        // Le contenu entier d'une note partagée : c'est la version commune de la fusion bloc par bloc (décision D113).
        var baseBlocks: String?
        if record.key.kind == .note, let blocks = record.fields.text("blocks"), !NoteCipher.isSealed(blocks) {
            var isShared = record.origin != nil || record.shareToken != nil
            if !isShared { isShared = try shareInfo(of: record.key, in: db) != nil }
            if isShared { baseBlocks = blocks }
        }
        try db.execute(
            sql: "INSERT OR REPLACE INTO syncRecord (kind, recordId, systemFields, base, origin, baseBlocks) VALUES (?, ?, ?, ?, ?, ?)",
            arguments: [
                record.key.kind.rawValue, record.key.id, record.systemFields, String(bytes: json, encoding: .utf8) ?? "{}",
                record.origin, baseBlocks,
            ]
        )
    }

    /// Le contenu entier de la dernière version synchronisée d'une note partagée, `nil` si on ne l'a pas gardé.
    static func loadBaseBlocks(_ key: RecordKey, in db: Database) throws -> String? {
        try String.fetchOne(
            db,
            sql: "SELECT baseBlocks FROM syncRecord WHERE kind = ? AND recordId = ?",
            arguments: [key.kind.rawValue, key.id]
        )
    }

    private static func removeBase(_ key: RecordKey, in db: Database) throws {
        try db.execute(
            sql: "DELETE FROM syncRecord WHERE kind = ? AND recordId = ?",
            arguments: [key.kind.rawValue, key.id]
        )
    }

    static func loadFields(_ key: RecordKey, in db: Database) throws -> SyncFields? {
        switch key.kind {
        case .note: try Note.fetchOne(db, key: key.id).map(SyncCodec.fields(of:))
        case .task: try TaskItem.fetchOne(db, key: key.id).map(SyncCodec.fields(of:))
        case .space: try Space.fetchOne(db, key: key.id).map(SyncCodec.fields(of:))
        case .attachment: try Attachment.fetchOne(db, key: key.id).map(SyncCodec.fields(of:))
        case .smartFolder: try SmartFolder.fetchOne(db, key: key.id).map(SyncCodec.fields(of:))
        case .smartTaskList: try SmartTaskList.fetchOne(db, key: key.id).map(SyncCodec.fields(of:))
        case .noteLock: try NoteLockRecord.fetchOne(db, key: key.id).map(SyncCodec.fields(of:))
        }
    }

    private func writeRow(_ key: RecordKey, fields: SyncFields, in db: Database) throws {
        switch key.kind {
        case .note: try SyncCodec.note(id: key.id, fields: fields).save(db)
        case .task: try SyncCodec.task(id: key.id, fields: fields).save(db)
        case .space: try SyncCodec.space(id: key.id, fields: fields).save(db)
        case .smartFolder: try SyncCodec.smartFolder(id: key.id, fields: fields).save(db)
        case .smartTaskList: try SyncCodec.smartTaskList(id: key.id, fields: fields).save(db)
        case .noteLock: try SyncCodec.noteLock(id: key.id, fields: fields).save(db)
        case .attachment:
            try SyncCodec.attachment(id: key.id, fields: fields, fileName: attachments.fileName(for: key.id)).save(db)
        }
    }

    private func deleteRow(_ key: RecordKey, in db: Database) throws {
        switch key.kind {
        case .note: _ = try Note.deleteOne(db, key: key.id)
        case .task: _ = try TaskItem.deleteOne(db, key: key.id)
        case .space: _ = try Space.deleteOne(db, key: key.id)
        case .attachment: _ = try Attachment.deleteOne(db, key: key.id)
        case .smartFolder: _ = try SmartFolder.deleteOne(db, key: key.id)
        case .smartTaskList: _ = try SmartTaskList.deleteOne(db, key: key.id)
        case .noteLock: _ = try NoteLockRecord.deleteOne(db, key: key.id)
        }
    }
}
