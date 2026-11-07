import Foundation
import GRDB

/// L'état de partage des éléments, lu et écrit dans la base locale (décision D113).
public final class ShareRepository: Sendable {
    let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    public func info(for itemId: UUID) async throws -> ShareInfo? {
        try await database.reader.read { db in try ShareInfo.fetchOne(db, key: itemId) }
    }

    /// Lecture immédiate, pour décider d'un affichage avant le premier dessin (l'éditeur en lecture seule). La table est minuscule.
    public func infoNow(for itemId: UUID) -> ShareInfo? {
        try? database.reader.read { db in try ShareInfo.fetchOne(db, key: itemId) }
    }

    /// Tous les éléments partagés, par identifiant. Se remet à jour à chaque changement.
    public func observeAll() -> AsyncValueObservation<[UUID: ShareInfo]> {
        ValueObservation
            .tracking { db in
                Dictionary(try ShareInfo.fetchAll(db).map { ($0.itemId, $0) }, uniquingKeysWith: { first, _ in first })
            }
            .values(in: database.reader)
    }

    public func observe(_ itemId: UUID) -> AsyncValueObservation<ShareInfo?> {
        ValueObservation
            .tracking { db in try ShareInfo.fetchOne(db, key: itemId) }
            .values(in: database.reader)
    }

    /// Enregistre l'état de partage d'un élément.
    public func save(_ info: ShareInfo) async throws {
        try await database.writer.write { db in try info.save(db) }
    }

    /// L'élément n'est plus partagé.
    public func remove(_ itemId: UUID) async throws {
        try await database.writer.write { db in _ = try ShareInfo.deleteOne(db, key: itemId) }
    }

    /// Vrai si l'utilisateur peut modifier l'élément. Un élément qui n'est pas partagé est toujours modifiable.
    public func canEdit(_ itemId: UUID) async throws -> Bool {
        try await info(for: itemId)?.canEdit ?? true
    }

    /// Ce qui empêche de partager la note, ou `nil` si elle peut l'être.
    public func blocker(forNote id: UUID) async throws -> ShareBlocker? {
        try await database.reader.read { db in
            guard let note = try Note.fetchOne(db, key: id) else { return nil }
            return Self.blocker(for: note, info: try ShareInfo.fetchOne(db, key: id))
        }
    }

    public static func blocker(for note: Note, info: ShareInfo?) -> ShareBlocker? {
        if note.deletedAt != nil { return .trashed }
        if info?.isReceived == true { return .received }
        if note.isLocked { return .locked }
        if note.hasLinkedTasks { return .linkedTasks }
        return nil
    }
}
