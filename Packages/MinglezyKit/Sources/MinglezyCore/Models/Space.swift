import Foundation
import GRDB

/// Conteneur unique de Minglezy : un dossier ou un projet (décision D4).
///
/// Une note ou une tâche appartient à au plus un espace. Un espace peut être
/// rangé dans un dossier, sur un seul niveau d'imbrication.
public struct Space: Codable, Sendable, Identifiable, Equatable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case folder
        case project
    }

    public enum Status: String, Codable, Sendable {
        case active
        case done
    }

    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var kind: Kind
    public var name: String
    /// N'a de sens que pour un projet ; un dossier reste `active`.
    public var status: Status
    public var parentId: UUID?
    public var sortOrder: Double
    public var color: String?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        name: String,
        status: Status = .active,
        parentId: UUID? = nil,
        sortOrder: Double = 0,
        color: String? = nil,
        now: Date = .now
    ) {
        self.id = id
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.kind = kind
        self.name = name
        self.status = status
        self.parentId = parentId
        self.sortOrder = sortOrder
        self.color = color
    }
}

extension Space: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "space"
}
