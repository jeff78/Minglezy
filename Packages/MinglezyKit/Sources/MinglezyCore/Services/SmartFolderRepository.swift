import Foundation
import GRDB

/// Lecture et écriture des dossiers intelligents (décision D81). Supprimer un dossier intelligent ne touche aucune note.
public final class SmartFolderRepository: Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    /// Insère le dossier intelligent ou met à jour celui qui porte le même identifiant.
    public func save(_ folder: SmartFolder, now: Date = .now) async throws {
        try await database.writer.write { db in
            var folder = folder
            folder.updatedAt = now
            try folder.save(db)
        }
    }

    public func smartFolder(id: UUID) async throws -> SmartFolder? {
        try await database.reader.read { db in
            try SmartFolder.filter(key: id).filter(Column("deletedAt") == nil).fetchOne(db)
        }
    }

    /// Un dossier intelligent supprimé reste un moment en base pour que la suppression parte vers iCloud. Il n'est pas
    /// montré dans « Supprimées récemment » : ce n'est qu'une règle de tri, qu'on refait en quelques secondes.
    public func delete(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try SmartFolder
                .filter(key: id)
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
    }

    /// Les dossiers intelligents dans l'ordre choisi, puis par nom.
    public func observeAll() -> AsyncValueObservation<[SmartFolder]> {
        ValueObservation
            .tracking { db in
                try SmartFolder
                    .filter(Column("deletedAt") == nil)
                    .order(Column("sortOrder"), Column("name"))
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }
}
