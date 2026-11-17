import CryptoKit
import Foundation
import GRDB

/// Lecture et écriture des notes. Tout passe par la base locale.
public final class NoteRepository: Sendable {
    let database: AppDatabase
    let attachments: AttachmentStore

    public init(database: AppDatabase, attachments: AttachmentStore) {
        self.database = database
        self.attachments = attachments
    }

    /// Insère la note ou met à jour celle qui porte le même identifiant.
    public func save(_ note: Note) async throws {
        let sealsPlainText = try await database.writer.write { db -> Bool in
            try Self.requireEditable(note.id, in: db)
            try Self.requireMovableIfChanged(note, in: db)
            let previous = try Note.fetchOne(db, key: note.id)
            try note.save(db)
            // Une note partagée garde sa version (D129).
            try NoteVersions.noteSaved(note, previous: previous, in: db)
            return Self.seals(note, over: previous)
        }
        if sealsPlainText { await database.eraseJournal() }
    }

    /// Vrai quand cet enregistrement chiffre une note qui était en clair dans la base : son texte est encore dans le journal (D180).
    static func seals(_ note: Note, over previous: Note?) -> Bool {
        note.isLocked && previous.map { !$0.isLocked } == true
    }

    /// Enregistre la note depuis l'éditeur sans jamais écraser un contenu plus récent venu d'ailleurs.
    ///
    /// `known` est la note telle que l'éditeur la connaît : relue de la base à l'ouverture ou à son dernier
    /// enregistrement. Si la base a changé depuis ET que le titre ou le texte n'est plus celui que l'éditeur
    /// connaissait (par exemple après un échange avec iCloud), la version de l'éditeur est gardée dans une copie
    /// « (copie en conflit) » et la note de la base n'est pas touchée. Un changement qui ne touche pas au
    /// contenu, comme un favori ou un rangement, n'est pas un conflit et il est gardé, sauf si l'éditeur l'a changé
    /// lui aussi. Renvoie la note enregistrée, telle que la base la garde, c'est-à-dire la copie en cas de conflit.
    public func saveEdited(_ note: Note, basedOn known: Note?) async throws -> Note {
        let (saved, sealsPlainText) = try await database.writer.write { db -> (Note, Bool) in
            try Self.requireEditable(note.id, in: db)
            var note = note
            try Self.requireMovableIfChanged(note, in: db)
            let previous = try Note.fetchOne(db, key: note.id)
            if let known, let current = previous,
                current.updatedAt.databaseMilliseconds != known.updatedAt.databaseMilliseconds
            {
                if current.title != known.title || current.blocks != known.blocks {
                    // Une note partagée est fusionnée avec ce que les autres ont écrit : chacun garde son texte (décision D113).
                    // Une note à soi, modifiée ailleurs, garde la règle de la copie en conflit (D30).
                    if try ShareResolver.info(forNote: note.id, in: db) != nil, !note.isLocked, !known.isLocked, !current.isLocked {
                        let merged = NoteMerge.merge(base: known.blockList, local: note.blockList, remote: current.blockList)
                        note.title = NoteMerge.mergeTitle(
                            base: known.title, local: note.title, remote: current.title,
                            localIsNewer: note.updatedAt >= current.updatedAt)
                        note.setBlocks(merged)
                    } else {
                        let copy = try Self.insertConflictCopy(of: note, attachments: self.attachments, in: db)
                        return (try Note.fetchOne(db, key: copy.id) ?? copy, false)
                    }
                }
                // Mis en favori ou rangé ailleurs pendant l'édition : l'enregistrement ne le défait pas.
                if note.isFavorite == known.isFavorite { note.isFavorite = current.isFavorite }
                if note.spaceId == known.spaceId { note.spaceId = current.spaceId }
            }
            try note.save(db)
            let saved = try Note.fetchOne(db, key: note.id) ?? note
            // Une note partagée garde sa version (D129).
            try NoteVersions.noteSaved(saved, previous: previous, in: db)
            // On renvoie la note telle que la base la garde : ses dates sont à la milliseconde (D8).
            return (saved, Self.seals(saved, over: previous))
        }
        // La note vient d'être chiffrée : son texte en clair ne reste pas dans le journal de la base (D180).
        if sealsPlainText { await database.eraseJournal() }
        return saved
    }

    /// Garde `note` sous un nouvel identifiant, avec « (copie en conflit) » après son titre.
    /// Les pièces jointes sont dupliquées pour que la copie vive sa propre vie (corbeille, purge, export).
    public static func insertConflictCopy(of note: Note, attachments: AttachmentStore, in db: Database) throws -> Note {
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let copyTitle = title.isEmpty
            ? String(localized: "Note (copie en conflit)", bundle: .minglezyCore)
            : String(localized: "\(title) (copie en conflit)", bundle: .minglezyCore)
        return try insertCopy(of: note, titled: copyTitle, attachments: attachments, in: db)
    }

    /// Crée une copie de la note, qui est à elle seule : nouvel identifiant, pièces jointes dupliquées. Quand `unlinkTasks`
    /// est vrai, les cases ne restent pas liées aux tâches de la note d'origine (une tâche n'a qu'une seule case).
    static func insertCopy(
        of note: Note,
        titled title: String,
        unlinkTasks: Bool = false,
        keepsFavorite: Bool = true,
        attachments: AttachmentStore,
        in db: Database
    ) throws -> Note {
        var copy = note
        copy.id = UUID()
        copy.createdAt = .now
        copy.updatedAt = .now
        copy.deletedAt = nil
        copy.title = title
        if !keepsFavorite { copy.isFavorite = false }

        // Le contenu d'une note verrouillée est chiffré : on ne peut ni y trouver les pièces jointes ni y défaire les liens. La copie
        // garde l'enveloppe telle quelle, sans perdre le contenu. Ses pièces jointes restent celles de l'original (jalon 4, D95).
        if note.isLocked {
            try copy.insert(db)
            return copy
        }

        var blocks = note.blockList
        for index in blocks.indices {
            guard blocks[index].kind.hasAttachmentFile, let oldId = blocks[index].attachmentId, attachments.fileExists(id: oldId)
            else { continue }
            let newId = UUID()
            let source = attachments.fileURL(for: oldId)
            let fileExtension = attachments.fileExtension(for: oldId)
            guard (try? attachments.adopt(fileAt: source, id: newId, fileExtension: fileExtension, move: false)) != nil else { continue }
            let old = try Attachment.fetchOne(db, key: oldId)
            try Attachment(
                id: newId,
                noteId: copy.id,
                localFileName: attachments.fileName(for: newId),
                mimeType: old?.mimeType ?? "image/jpeg",
                width: old?.width,
                height: old?.height
            ).insert(db)
            blocks[index].attachmentId = newId
        }
        if unlinkTasks {
            for index in blocks.indices { blocks[index].taskId = nil }
        }
        copy.setBlocks(blocks)
        try copy.insert(db)
        return copy
    }

    /// Dupliquer une note : une copie rangée au même endroit, avec ses pièces jointes, titrée « … (copie) » quand elle a un titre.
    /// Elle n'est pas en favori et ses cases ne sont pas liées aux tâches de l'original. Renvoie `nil` si la note n'existe
    /// plus ou est à la corbeille.
    @discardableResult
    public func duplicate(id: UUID) async throws -> Note? {
        let attachments = attachments
        return try await database.writer.write { db in
            guard let note = try Note.fetchOne(db, key: id), note.deletedAt == nil else { return nil }
            let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let copy = try Self.insertCopy(
                of: note,
                titled: title.isEmpty ? "" : String(localized: "\(title) (copie)", bundle: .minglezyCore),
                unlinkTasks: true,
                keepsFavorite: false,
                attachments: attachments,
                in: db
            )
            return try Note.fetchOne(db, key: copy.id) ?? copy
        }
    }

    public func note(id: UUID) async throws -> Note? {
        try await database.reader.read { db in
            try Note.fetchOne(db, key: id)
        }
    }

    /// L'état de chaque note visée par un lien. Une note absente de la base, à la corbeille ou vide est `missing`.
    public func linkStates(ids: [UUID]) async throws -> [UUID: NoteLinkState] {
        guard !ids.isEmpty else { return [:] }
        return try await database.reader.read { db in
            let notes = try Note.filter(ids.contains(Column("id"))).fetchAll(db)
            var result: [UUID: NoteLinkState] = [:]
            for id in ids { result[id] = .missing }
            for note in notes where note.deletedAt == nil {
                result[note.id] = note.isLocked ? .locked : .available(title: note.suggestedTitle ?? "")
            }
            return result
        }
    }

    /// Les notes qu'on peut lier : vivantes, non verrouillées, avec un titre qui contient `query` (sans tenir compte des accents ni
    /// de la casse). Les plus récentes d'abord, 50 au plus. `excluding` est la note qu'on écrit : elle ne se lie pas à elle-même.
    public func linkCandidates(matching query: String, excluding: UUID?) async throws -> [NoteLinkCandidate] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // Toutes les notes sont parcourues, des plus récentes aux plus anciennes, jusqu'à 50 trouvées : une note ancienne se
        // retrouve aussi par son titre (avant, seules les 500 plus récentes étaient lues, D147).
        return try await database.reader.read { db in
            var found: [NoteLinkCandidate] = []
            let cursor = try Note.filter(Column("deletedAt") == nil).order(Column("updatedAt").desc).fetchCursor(db)
            while found.count < 50, let note = try cursor.next() {
                guard note.id != excluding, !note.isLocked, !note.isBlank, let title = note.suggestedTitle,
                    trimmed.isEmpty || title.localizedStandardContains(trimmed)
                else { continue }
                found.append(NoteLinkCandidate(id: note.id, title: title, updatedAt: note.updatedAt))
            }
            return found
        }
    }

    /// Suit une note : chaque version que la base garde, y compris celles qui arrivent d'ailleurs.
    public func observe(id: UUID) -> AsyncValueObservation<Note?> {
        ValueObservation
            .tracking { db in try Note.fetchOne(db, key: id) }
            .values(in: database.reader)
    }

    /// Refuse l'écriture d'une note partagée en lecture seule (décision D113). Le serveur la refuserait aussi.
    static func requireEditable(_ id: UUID, in db: Database) throws {
        try ShareResolver.requireEditable(try ShareResolver.info(forNote: id, in: db))
    }

    /// Une note enregistrée avec un autre dossier que celui de la base est une note rangée ailleurs : mêmes règles que `move`.
    static func requireMovableIfChanged(_ note: Note, in db: Database) throws {
        guard let current = try Note.fetchOne(db, key: note.id), current.spaceId != note.spaceId else { return }
        try requireMovable(note.id, to: note.spaceId, in: db)
    }

    /// Ranger une note : dans un dossier partagé, le rangement est au propriétaire (décision D113).
    static func requireMovable(_ id: UUID, to spaceId: UUID?, in db: Database) throws {
        try ShareResolver.requireMovable(
            current: try ShareResolver.info(forNote: id, in: db),
            into: try ShareResolver.info(forSpace: spaceId, in: db),
            ownShare: try ShareInfo.fetchOne(db, key: id)
        )
    }

    /// Les notes qu'on peut mettre à la corbeille. Une note reçue d'une autre personne ne va pas à la corbeille : la mettre à la
    /// corbeille la supprimerait chez tout le monde, on la quitte (`SharingControlling.leave`). Dans un dossier partagé, on peut
    /// supprimer ce qu'on a le droit de modifier, et le propriétaire le retrouve dans sa corbeille (décision D113, B).
    static func trashableIds(_ ids: [UUID], in db: Database) throws -> [UUID] {
        try ids.filter { try ShareResolver.removalOfNote(try ShareResolver.info(forNote: $0, in: db)) == .trash }
    }

    /// Suppression logique : la note reste en base pour la corbeille et la synchronisation.
    public func trash(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Note
                .filter(keys: try Self.trashableIds([id], in: db))
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
    }

    /// Range la note dans un espace, ou la sort de son espace quand `spaceId` est `nil`.
    public func move(id: UUID, to spaceId: UUID?, now: Date = .now) async throws {
        try await database.writer.write { db in
            try Self.requireMovable(id, to: spaceId, in: db)
            _ =
                try Note
                .filter(key: id)
                .updateAll(db, Column("spaceId").set(to: spaceId), Column("updatedAt").set(to: now))
        }
    }

    public func setFavorite(_ isFavorite: Bool, id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Note
                .filter(key: id)
                .updateAll(db, Column("isFavorite").set(to: isFavorite), Column("updatedAt").set(to: now))
        }
    }

    /// Plusieurs notes à la fois, pour la sélection dans une liste (décision D80).
    public func trash(ids: [UUID], now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Note
                .filter(keys: try Self.trashableIds(ids, in: db))
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
    }

    public func move(ids: [UUID], to spaceId: UUID?, now: Date = .now) async throws {
        try await database.writer.write { db in
            for id in ids { try Self.requireMovable(id, to: spaceId, in: db) }
            _ =
                try Note
                .filter(keys: ids)
                .updateAll(db, Column("spaceId").set(to: spaceId), Column("updatedAt").set(to: now))
        }
    }

    public func setFavorite(_ isFavorite: Bool, ids: [UUID], now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Note
                .filter(keys: ids)
                .updateAll(db, Column("isFavorite").set(to: isFavorite), Column("updatedAt").set(to: now))
        }
    }

    /// Toutes les notes vivantes et non vides, sous la forme légère des listes (`NoteListItem`), dans un ordre quelconque.
    /// Le tri et le filtre se font ensuite en mémoire. La liste se met à jour à chaque changement de la base.
    public func observeListItems() -> AsyncValueObservation<[NoteListItem]> {
        ValueObservation
            .tracking { db in
                try NoteListItem.fetchAll(db, sql: NoteListItem.query)
            }
            .values(in: database.reader)
    }

    /// Les notes en favori, de la plus récente à la plus ancienne.
    public func observeFavorites() -> AsyncValueObservation<[Note]> {
        ValueObservation
            .tracking { db in
                try Note
                    .filter(Column("deletedAt") == nil && Column("isFavorite") == true)
                    .filter(Column("title") != "" || Column("blocks") != "[]")
                    .order(Column("updatedAt").desc)
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }

    /// Notes récentes, de la plus récente à la plus ancienne. Les notes supprimées
    /// et celles où rien n'a été écrit n'apparaissent pas. La liste se met à jour
    /// à chaque changement de la base.
    public func observeRecent(limit: Int = 30) -> AsyncValueObservation<[Note]> {
        ValueObservation
            .tracking { db in
                try Note
                    .filter(Column("deletedAt") == nil)
                    .filter(Column("title") != "" || Column("blocks") != "[]")
                    .order(Column("updatedAt").desc)
                    .limit(limit)
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }

    /// Le titre des notes d'où vient au moins une tâche vivante, par identifiant de note. Une note sans titre prend sa
    /// première ligne, une note vide ou supprimée n'y figure pas. Seul le début du texte est lu, car une longue note
    /// ne doit pas être relue entière à chaque changement.
    public func observeOriginTitles() -> AsyncValueObservation<[UUID: String]> {
        ValueObservation
            .tracking { db in
                let rows = try Row.fetchAll(
                    db,
                    sql: """
                        SELECT id, title, substr(plainText, 1, 200) AS start FROM note
                        WHERE deletedAt IS NULL
                          AND id IN (SELECT sourceNoteId FROM task WHERE deletedAt IS NULL AND sourceNoteId IS NOT NULL)
                        """
                )
                var titles: [UUID: String] = [:]
                for row in rows {
                    let id: UUID = row["id"]
                    let title: String = row["title"]
                    let start: String = row["start"]
                    if let shown = NoteContent.suggestedTitle(title: title, plainText: start) { titles[id] = shown }
                }
                return titles
            }
            .values(in: database.reader)
    }

    /// Réduit l'image, l'enregistre et renvoie l'identifiant de la pièce jointe,
    /// ou `nil` si les données ne sont pas une image lisible.
    /// `key` : la clé d'une note verrouillée, qui chiffre l'image avant de l'écrire (D129).
    @concurrent
    public func addImage(_ data: Data, noteId: UUID, sealedWith key: SymmetricKey? = nil) async throws -> UUID? {
        guard let encoded = ImageEncoder.jpeg(from: data) else { return nil }
        let id = UUID()
        try attachments.write(encoded.data, id: id, sealedWith: key)
        let record = Attachment(
            id: id,
            noteId: noteId,
            localFileName: attachments.fileName(for: id),
            mimeType: "image/jpeg",
            width: encoded.width,
            height: encoded.height
        )
        try await database.writer.write { db in
            try record.insert(db)
        }
        return id
    }
}
