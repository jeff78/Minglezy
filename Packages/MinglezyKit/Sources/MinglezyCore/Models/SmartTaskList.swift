import Foundation
import GRDB

/// Une liste intelligente de tâches : un nom et des critères enregistrés (décision D128). Elle ne contient rien, elle montre les
/// tâches qui répondent aux critères, et se met à jour toute seule. C'est l'équivalent, pour les tâches, du dossier intelligent
/// des notes (D81).
public struct SmartTaskList: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var name: String
    /// Les critères, en JSON (`TaskFilter`). Un texte illisible, venu d'une version plus récente, ne filtre rien.
    public var rules: String
    public var sortOrder: Double

    public init(
        id: UUID = UUID(),
        name: String,
        filter: TaskFilter = TaskFilter(),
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

    public var filter: TaskFilter {
        get { TaskFilter(json: rules) }
        set { rules = newValue.json }
    }
}

extension SmartTaskList: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "smartTaskList"
}
