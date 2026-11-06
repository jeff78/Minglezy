import Foundation
import GRDB

/// Un dossier intelligent : un nom et des critères enregistrés (décision D81). Il ne contient rien, il montre
/// les notes qui répondent aux critères, et la liste se met à jour toute seule.
public struct SmartFolder: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var name: String
    /// Les critères, en JSON (`NoteFilter`). Un texte illisible, venu d'une version plus récente, ne filtre rien.
    public var rules: String
    public var sortOrder: Double

    public init(
        id: UUID = UUID(),
        name: String,
        filter: NoteFilter = NoteFilter(),
        sortOrder: Double = 0,
        now: Date = .now
    ) {
        self.id = id
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.name = name
        self.rules = filter.json
        self.sortOrder = sortOrder
    }

    public var filter: NoteFilter {
        get { NoteFilter(json: rules) }
        set { rules = newValue.json }
    }
}

extension SmartFolder: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "smartFolder"
}
