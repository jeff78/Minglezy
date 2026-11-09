import Foundation
import GRDB

/// Lecture et écriture des listes intelligentes de tâches (décision D128). Supprimer une liste intelligente ne touche aucune tâche.
public final class SmartTaskListRepository: Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    /// Insère la liste intelligente ou met à jour celle qui porte le même identifiant.
    public func save(_ list: SmartTaskList, now: Date = .now) async throws {
        try await database.writer.write { db in
            var list = list
            list.updatedAt = now
            try list.save(db)
        }
    }

    public func smartTaskList(id: UUID) async throws -> SmartTaskList? {
        try await database.reader.read { db in
            try SmartTaskList.filter(key: id).filter(Column("deletedAt") == nil).fetchOne(db)
        }
    }

    /// Une liste intelligente supprimée reste un moment en base pour que la suppression parte vers iCloud. Elle n'est pas
    /// montrée dans « Supprimées récemment » : ce n'est qu'une règle de tri, qu'on refait en quelques secondes.
    public func delete(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try SmartTaskList
                .filter(key: id)
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
    }

    /// Les listes intelligentes de tâches dans l'ordre choisi, puis par nom.
    public func observeAll() -> AsyncValueObservation<[SmartTaskList]> {
        ValueObservation
            .tracking { db in
                try SmartTaskList
                    .filter(Column("deletedAt") == nil)
                    .order(Column("sortOrder"), Column("name"))
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }
}
