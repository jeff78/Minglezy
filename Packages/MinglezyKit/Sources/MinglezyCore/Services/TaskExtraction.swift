import Foundation

/// Une tâche repérée dans une note, proposée à l'utilisateur avant d'être créée.
public struct ExtractedTask: Sendable, Equatable, Identifiable {
    public let id: UUID
    public var title: String
    public var dueDate: Date?

    public init(id: UUID = UUID(), title: String, dueDate: Date? = nil) {
        self.id = id
        self.title = title
        self.dueDate = dueDate
    }
}

/// Pourquoi l'extraction n'est pas possible sur cet iPhone.
public enum TaskExtractionAvailability: Sendable, Equatable {
    case available
    /// L'iPhone ne peut pas faire tourner l'IA d'Apple.
    case deviceNotEligible
    /// Apple Intelligence est éteint dans les réglages de l'iPhone.
    case notEnabled
    /// Le modèle est en cours de téléchargement.
    case notReady
}

public enum TaskExtractionError: Error, Equatable {
    /// La note est trop longue pour le modèle, ou il a refusé de répondre.
    case failed
}

/// Repère les tâches d'une note. L'implémentation réelle (`MinglezyAI`) utilise l'IA de l'iPhone, sans réseau :
/// le texte de la note ne quitte jamais l'appareil.
///
/// Ce n'est pas un `SuggestionProvider` : l'extraction se lance à la demande et propose plusieurs tâches à cocher,
/// alors qu'un fournisseur de suggestions rend au plus une proposition automatique à la sortie d'une note.
public protocol TaskExtracting: Sendable {
    var availability: TaskExtractionAvailability { get }
    func extractTasks(from note: Note, now: Date) async throws -> [ExtractedTask]
}

/// Sans IA. Valeur par défaut des aperçus et des tests.
public struct NoTaskExtractor: TaskExtracting {
    public init() {}
    public var availability: TaskExtractionAvailability { .deviceNotEligible }
    public func extractTasks(from note: Note, now: Date) async throws -> [ExtractedTask] { [] }
}

/// Un extracteur aux réponses fixes, pour les tests et les parcours d'interface (`-fake-ai`).
public struct CannedTaskExtractor: TaskExtracting {
    private let tasks: [ExtractedTask]
    private let failure: Bool
    public let availability: TaskExtractionAvailability

    public init(tasks: [ExtractedTask], failure: Bool = false, availability: TaskExtractionAvailability = .available) {
        self.tasks = tasks
        self.failure = failure
        self.availability = availability
    }

    public func extractTasks(from note: Note, now: Date) async throws -> [ExtractedTask] {
        if failure { throw TaskExtractionError.failed }
        return tasks
    }
}
