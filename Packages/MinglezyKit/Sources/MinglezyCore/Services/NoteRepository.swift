import Foundation
import GRDB

/// Lecture et écriture des notes. Tout passe par la base locale.
public final class NoteRepository: Sendable {
    private let database: AppDatabase
    private let attachments: AttachmentStore

    public init(database: AppDatabase, attachments: AttachmentStore) {
        self.database = database
        self.attachments = attachments
    }

    /// Insère la note ou met à jour celle qui porte le même identifiant.
    public func save(_ note: Note) async throws {
        try await database.writer.write { db in
            try note.save(db)
        }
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
        try await database.writer.write { db in
            var note = note
            if let known, let current = try Note.fetchOne(db, key: note.id),
                Self.milliseconds(current.updatedAt) != Self.milliseconds(known.updatedAt)
            {
                if current.title != known.title || current.blocks != known.blocks {
                    let copy = try Self.insertConflictCopy(of: note, attachments: self.attachments, in: db)
                    return try Note.fetchOne(db, key: copy.id) ?? copy
                }
                // Mis en favori ou rangé ailleurs pendant l'édition : l'enregistrement ne le défait pas.
                if note.isFavorite == known.isFavorite { note.isFavorite = current.isFavorite }
                if note.spaceId == known.spaceId { note.spaceId = current.spaceId }
            }
            try note.save(db)
            // On renvoie la note telle que la base la garde : ses dates sont à la milliseconde (D8).
            return try Note.fetchOne(db, key: note.id) ?? note
        }
    }

    private static func milliseconds(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    /// Garde `note` sous un nouvel identifiant, avec « (copie en conflit) » après son titre.
    /// Les images sont dupliquées pour que la copie vive sa propre vie (corbeille, purge, export).
    public static func insertConflictCopy(of note: Note, attachments: AttachmentStore, in db: Database) throws -> Note {
        var copy = note
        copy.id = UUID()
        copy.createdAt = .now
        copy.updatedAt = .now
        copy.deletedAt = nil
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        copy.title = (title.isEmpty ? "Note" : title) + " (copie en conflit)"

        var blocks = note.blockList
        for index in blocks.indices {
            guard blocks[index].kind == .image, let oldId = blocks[index].attachmentId else { continue }
            let newId = UUID()
            guard let data = attachments.data(for: oldId), (try? attachments.write(data, id: newId)) != nil else { continue }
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
        copy.setBlocks(blocks)
        try copy.insert(db)
        return copy
    }

    public func note(id: UUID) async throws -> Note? {
        try await database.reader.read { db in
            try Note.fetchOne(db, key: id)
        }
    }

    /// Suppression logique : la note reste en base pour la corbeille et la synchronisation.
    public func trash(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Note
                .filter(key: id)
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
    }

    /// Range la note dans un espace, ou la sort de son espace quand `spaceId` est `nil`.
    public func move(id: UUID, to spaceId: UUID?, now: Date = .now) async throws {
        try await database.writer.write { db in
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

    /// Réduit l'image, l'enregistre et renvoie l'identifiant de la pièce jointe,
    /// ou `nil` si les données ne sont pas une image lisible.
    @concurrent
    public func addImage(_ data: Data, noteId: UUID) async throws -> UUID? {
        guard let encoded = ImageEncoder.jpeg(from: data) else { return nil }
        let id = UUID()
        try attachments.write(encoded.data, id: id)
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
