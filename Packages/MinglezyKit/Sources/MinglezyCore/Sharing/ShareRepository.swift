import Foundation
import GRDB

/// L'état de partage des éléments, lu et écrit dans la base locale (décision D113).
public final class ShareRepository: Sendable {
    let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    /// La ligne de partage de cet élément, si c'est la racine d'un partage.
    public func info(for itemId: UUID) async throws -> ShareInfo? {
        try await database.reader.read { db in try ShareInfo.fetchOne(db, key: itemId) }
    }

    /// Le partage dont fait partie une note : le sien, ou celui de son dossier.
    public func info(forNote id: UUID) async throws -> ShareInfo? {
        try await database.reader.read { db in try ShareResolver.info(forNote: id, in: db) }
    }

    /// Lecture immédiate, pour décider d'un affichage avant le premier dessin (l'éditeur en lecture seule). La table est minuscule.
    public func infoNow(forNote id: UUID) -> ShareInfo? {
        try? database.reader.read { db in try ShareResolver.info(forNote: id, in: db) }
    }

    public func infoNow(forSpace id: UUID) -> ShareInfo? {
        try? database.reader.read { db in try ShareResolver.info(forSpace: id, in: db) }
    }

    /// Tous les éléments partagés, par identifiant. Se remet à jour à chaque changement.
    public func observeAll() -> AsyncValueObservation<[UUID: ShareInfo]> {
        ValueObservation
            .tracking { db in
                Dictionary(try ShareInfo.fetchAll(db).map { ($0.itemId, $0) }, uniquingKeysWith: { first, _ in first })
            }
            .values(in: database.reader)
    }

    /// Suit le partage dont fait partie une note.
    public func observe(note id: UUID) -> AsyncValueObservation<ShareInfo?> {
        ValueObservation
            .tracking { db in try ShareResolver.info(forNote: id, in: db) }
            .values(in: database.reader)
    }

    /// Suit le partage dont fait partie un dossier.
    public func observe(space id: UUID) -> AsyncValueObservation<ShareInfo?> {
        ValueObservation
            .tracking { db in try ShareResolver.info(forSpace: id, in: db) }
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

    /// Vrai si l'utilisateur peut modifier la note. Une note qui n'est pas partagée est toujours modifiable.
    public func canEdit(note id: UUID) async throws -> Bool {
        try await info(forNote: id)?.canEdit ?? true
    }

    /// Ce qui empêche de partager la note, ou `nil` si elle peut l'être.
    public func blocker(forNote id: UUID) async throws -> ShareBlocker? {
        try await database.reader.read { db in
            guard let note = try Note.fetchOne(db, key: id) else { return nil }
            return Self.blocker(for: note, info: try ShareResolver.info(forNote: id, in: db), ownRow: try ShareInfo.fetchOne(db, key: id))
        }
    }

    /// `info` est le partage dont fait partie la note (le sien ou celui de son dossier), `ownRow` le sien seulement.
    public static func blocker(for note: Note, info: ShareInfo?, ownRow: ShareInfo? = nil) -> ShareBlocker? {
        if note.deletedAt != nil { return .trashed }
        if info?.isReceived == true { return .received }
        if info != nil, ownRow == nil { return .inSharedFolder }
        if note.isLocked { return .locked }
        if note.hasLinkedTasks { return .linkedTasks }
        return nil
    }

    /// Ce qui empêche de partager le dossier, ou `nil` s'il peut l'être.
    public func blocker(forSpace id: UUID) async throws -> ShareBlocker? {
        try await database.reader.read { db in
            guard let space = try Space.fetchOne(db, key: id) else { return nil }
            if space.deletedAt != nil { return .trashed }
            let info = try ShareResolver.info(forSpace: id, in: db)
            if info?.isReceived == true { return .received }
            // Déjà dans un dossier partagé (le dossier parent est partagé) : il est partagé avec lui.
            if let info, info.itemId != id { return .containsShared }
            // Un dossier, ou une note, déjà partagé à part dans ce dossier : un élément n'appartient qu'à un partage.
            let inside = try Int.fetchOne(
                db,
                sql: """
                    SELECT EXISTS (
                        SELECT 1 FROM shareInfo s
                        WHERE s.itemId IN (SELECT id FROM space WHERE parentId = ?1)
                           OR s.itemId IN (SELECT id FROM note WHERE spaceId = ?1 OR spaceId IN (SELECT id FROM space WHERE parentId = ?1))
                    )
                    """,
                arguments: [id]
            )
            return inside == 1 ? .containsShared : nil
        }
    }
}
