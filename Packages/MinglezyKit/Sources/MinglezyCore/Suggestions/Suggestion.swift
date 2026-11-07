import Foundation

/// Une proposition d'organisation pour une note, affichée discrètement et toujours ignorable.
public struct Suggestion: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable {
        /// Créer une tâche par ligne à cocher, ou par action repérée dans la note.
        case createTasks(titles: [String])
        /// Créer une tâche avec l'échéance repérée dans le texte.
        case createTask(title: String, dueDate: Date)
    }

    public let noteId: UUID
    public let kind: Kind

    public init(noteId: UUID, kind: Kind) {
        self.noteId = noteId
        self.kind = kind
    }

    /// La famille de la suggestion. Une suggestion ignorée pour une note ne revient pas pour cette famille.
    public var family: String {
        switch kind {
        case .createTasks: "tasks"
        case .createTask: "date"
        }
    }

    public var id: String { "\(noteId.uuidString)-\(family)" }
}

/// Ce que le fournisseur de suggestions sait de la situation.
public struct SuggestionContext: Sendable {
    /// Vrai si des tâches ont déjà été créées à partir de cette note.
    public var hasTasksFromNote: Bool
    public var now: Date
    public var calendar: Calendar

    public init(
        hasTasksFromNote: Bool = false,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        self.hasTasksFromNote = hasTasksFromNote
        self.now = now
        self.calendar = calendar
    }
}

/// Produit une suggestion pour une note. Au MVP, des règles simples sur l'appareil (`RuleBasedSuggestionProvider`).
/// Une IA embarquée pourra se brancher ici sans toucher au reste (décision D5).
public protocol SuggestionProvider: Sendable {
    func suggestion(for note: Note, context: SuggestionContext) async -> Suggestion?
}
