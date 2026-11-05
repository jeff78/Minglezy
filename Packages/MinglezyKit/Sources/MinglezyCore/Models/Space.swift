import Foundation
import GRDB

/// Conteneur unique de Minglezy : un dossier (décisions D4 et D56).
///
/// Une note ou une tâche appartient à au plus un espace. Un espace peut être
/// rangé dans un dossier, sur un seul niveau d'imbrication.
public struct Space: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var name: String
    public var parentId: UUID?
    public var sortOrder: Double
    public var color: String?

    public init(
        id: UUID = UUID(),
        name: String,
        parentId: UUID? = nil,
        sortOrder: Double = 0,
        color: String? = nil,
        now: Date = .now
    ) {
        self.id = id
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.name = name
        self.parentId = parentId
        self.sortOrder = sortOrder
        self.color = color
    }
}

extension Space: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "space"
}
