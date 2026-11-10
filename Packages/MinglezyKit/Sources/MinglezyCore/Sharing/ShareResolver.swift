import Foundation
import GRDB

/// Ce qu'on a le droit de faire en retirant un élément de sa liste (décision D113).
public enum RemovalMode: Sendable, Equatable {
    /// À la corbeille. L'élément est à soi, ou il est dans un dossier partagé et on peut le modifier : il disparaît chez tout le monde.
    case trash
    /// On quitte le partage : l'élément disparaît d'ici, les autres le gardent.
    case leave
    /// Refusé : lecture seule, ou rangement du propriétaire seul.
    case denied
}

/// Les erreurs de rangement dans un dossier partagé.
public struct SharedStructureError: Error, Equatable, LocalizedError {
    public init() {}
    public var errorDescription: String? {
        String(localized: "Dans un dossier partagé, seul le propriétaire range les éléments.", bundle: .minglezyCore)
    }
}

public struct ShareConflictError: Error, Equatable, LocalizedError {
    public init() {}
    public var errorDescription: String? {
        String(
            localized: "Cette note est déjà partagée à part. Arrête son partage pour la ranger dans un dossier partagé.",
            bundle: .minglezyCore
        )
    }
}

/// De quel partage fait partie un élément. Une note ou un dossier peut être la racine d'un partage (sa ligne `shareInfo`). Une note,
/// une tâche ou un sous-dossier dans un dossier partagé fait partie du partage de ce dossier, sans ligne à lui (décision D113).
public enum ShareResolver {
    /// Le partage dont fait partie un dossier : le sien, ou celui du dossier qui le contient.
    public static func info(forSpace id: UUID?, in db: Database) throws -> ShareInfo? {
        var current = id
        var depth = 0
        while let spaceId = current, depth < 4 {
            if let info = try ShareInfo.fetchOne(db, key: spaceId) { return info }
            current = try UUID.fetchOne(db, sql: "SELECT parentId FROM space WHERE id = ?", arguments: [spaceId])
            depth += 1
        }
        return nil
    }

    /// Le partage propre à la note, sinon celui de son dossier.
    public static func info(forNote id: UUID, in db: Database) throws -> ShareInfo? {
        if let own = try ShareInfo.fetchOne(db, key: id) { return own }
        let spaceId = try UUID.fetchOne(db, sql: "SELECT spaceId FROM note WHERE id = ?", arguments: [id])
        return try info(forSpace: spaceId, in: db)
    }

    public static func info(forTask id: UUID, in db: Database) throws -> ShareInfo? {
        let spaceId = try UUID.fetchOne(db, sql: "SELECT spaceId FROM task WHERE id = ?", arguments: [id])
        return try info(forSpace: spaceId, in: db)
    }

    public static func info(forAttachment id: UUID, in db: Database) throws -> ShareInfo? {
        guard let noteId = try UUID.fetchOne(db, sql: "SELECT noteId FROM attachment WHERE id = ?", arguments: [id]) else { return nil }
        return try info(forNote: noteId, in: db)
    }

    /// Une note ou une tâche est-elle modifiable ? Sans partage, toujours.
    public static func requireEditable(_ info: ShareInfo?) throws {
        if let info, !info.canEdit { throw ReadOnlyError() }
    }

    // MARK: - Retirer un élément

    public static func removalOfNote(_ info: ShareInfo?) -> RemovalMode {
        guard let info, info.isReceived else { return .trash }
        if info.kind == ShareInfo.noteKind { return .leave }
        return info.canEdit ? .trash : .denied
    }

    public static func removalOfTask(_ info: ShareInfo?) -> RemovalMode {
        guard let info, info.isReceived else { return .trash }
        return info.canEdit ? .trash : .denied
    }

    /// Un dossier reçu se quitte par sa racine. Un sous-dossier d'un dossier partagé ne se supprime pas : il est au propriétaire.
    public static func removalOfSpace(id: UUID, _ info: ShareInfo?) -> RemovalMode {
        guard let info, info.isReceived else { return .trash }
        return info.itemId == id ? .leave : .denied
    }

    // MARK: - Ranger

    /// Une note ou une tâche peut-elle passer d'un dossier à un autre ? Dans un dossier partagé, le rangement est au propriétaire.
    /// On ne met pas non plus ce qui est à soi dans le dossier de quelqu'un d'autre : l'élément resterait dans la zone de l'utilisateur.
    public static func requireMovable(current: ShareInfo?, into target: ShareInfo?, ownShare: ShareInfo? = nil) throws {
        if let current, current.isReceived, current.kind == ShareInfo.spaceKind { throw SharedStructureError() }
        if let target, target.isReceived { throw SharedStructureError() }
        if let current, current.isReceived, target != nil { throw SharedStructureError() }
        // Une note déjà partagée à part ne peut pas entrer dans un dossier partagé : un élément n'appartient qu'à un partage.
        if let ownShare, ownShare.kind == ShareInfo.noteKind, target != nil { throw ShareConflictError() }
    }
}
