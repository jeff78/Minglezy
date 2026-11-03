import Foundation
import GRDB

public struct Note: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var title: String
    /// JSON du modèle de blocs. Le type Swift des blocs arrive avec l'éditeur (jalon 1).
    public var blocks: String
    /// Texte brut, utilisé par la recherche et l'export.
    public var plainText: String
    public var spaceId: UUID?
    public var isFavorite: Bool

    public init(
        id: UUID = UUID(),
        title: String = "",
        blocks: String = "[]",
        plainText: String = "",
        spaceId: UUID? = nil,
        isFavorite: Bool = false,
        now: Date = .now
    ) {
        self.id = id
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.title = title
        self.blocks = blocks
        self.plainText = plainText
        self.spaceId = spaceId
        self.isFavorite = isFavorite
    }
}

extension Note: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "note"
}
