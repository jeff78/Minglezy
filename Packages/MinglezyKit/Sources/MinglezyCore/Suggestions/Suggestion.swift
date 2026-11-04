import Foundation

/// Une proposition d'organisation pour une note, affichée discrètement et toujours ignorable.
public struct Suggestion: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable {
        /// Ranger la note dans un dossier ou un projet existant.
        case moveToSpace(id: UUID, name: String)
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
        case .moveToSpace: "move"
        case .createTasks: "tasks"
        case .createTask: "date"
        }
    }

    public var id: String { "\(noteId.uuidString)-\(family)" }
}

/// Ce que le fournisseur de suggestions sait de la situation.
public struct SuggestionContext: Sendable {
    /// Les dossiers et projets vivants.
    public var spaces: SpaceTree
    /// Le dossier ou projet utilisé le plus récemment, s'il l'a été cette semaine.
    public var recentSpaceId: UUID?
    /// Vrai si des tâches ont déjà été créées à partir de cette note.
    public var hasTasksFromNote: Bool
    public var now: Date
    public var calendar: Calendar

    public init(
        spaces: SpaceTree = SpaceTree(),
        recentSpaceId: UUID? = nil,
        hasTasksFromNote: Bool = false,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        self.spaces = spaces
        self.recentSpaceId = recentSpaceId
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
