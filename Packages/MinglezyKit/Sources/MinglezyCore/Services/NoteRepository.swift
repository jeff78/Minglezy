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
