import Foundation
import GRDB

/// Une tâche. Nommée `TaskItem` pour ne pas masquer `Task` de Swift Concurrency.
public struct TaskItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    /// Une tâche n'a pas forcément de priorité : `unset` est le choix par défaut. Le niveau sert à ordonner les tâches et se montre par un
    /// drapeau coloré, sans libellé (D100).
    /// Les valeurs enregistrées sont 0 (aucune) puis 1 à 3, comme au brief.
    public enum Priority: Int, Codable, Sendable, CaseIterable, Comparable {
        case unset = 0
        case low = 1
        case medium = 2
        case high = 3

        /// Ordre d'importance : haute, moyenne, sans priorité, basse.
        private var rank: Int {
            switch self {
            case .low: 0
            case .unset: 1
            case .medium: 2
            case .high: 3
            }
        }

        public static func < (lhs: Priority, rhs: Priority) -> Bool {
            lhs.rank < rhs.rank
        }
    }

    public enum Status: String, Codable, Sendable {
        case todo
        case done
    }

    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var title: String
    public var details: String
    public var dueAt: Date?
    public var reminderAt: Date?
    public var priority: Priority
    public var status: Status
    public var completedAt: Date?
    public var spaceId: UUID?
    /// Note d'origine quand la tâche vient d'une conversion.
    public var sourceNoteId: UUID?
    public var isFavorite: Bool
    /// Le rythme d'une tâche qui revient. Terminer une tâche qui se répète la fait passer à sa prochaine échéance.
    public var recurrence: Recurrence?
    /// La répétition personnalisée (D145) : intervalle, jours choisis, fin. `nil` pour une répétition simple ou sans
    /// répétition. La créer ou la changer est réservé à Minglezy Plus, mais une règle posée continue sans abonnement.
    public var recurrenceRule: RecurrenceRule?
    /// La liste d'éléments de la tâche, vide la plupart du temps (D65).
    public var checklist: [ChecklistItem]
    /// La place choisie à la main en glissant la tâche (D101). `nil` tant qu'on ne l'a pas déplacée : l'ordre est alors
    /// celui de D15. Les tâches placées à la main passent avant les autres, dans l'ordre de ce nombre.
    public var sortOrder: Double?
    /// Les rappels en plus du premier (`reminderAt`), quatre au plus (D128). Vide la plupart du temps. Ajouter le deuxième rappel
    /// et les suivants est réservé à Minglezy Plus, mais ceux qui existent sonnent toujours quand l'abonnement s'arrête.
    public var extraReminders: [Date]
    /// L'heure de début d'un bloc de temps (D128), en minutes depuis minuit **le jour de l'échéance**. `nil` pour une tâche sans
    /// heure. Comptée depuis minuit plutôt qu'enregistrée comme une date, elle suit l'échéance : déposer la tâche sur un autre
    /// jour du calendrier ou la voir revenir (D61) garde la même heure. Sans échéance, elle n'a pas de sens.
    public var startMinute: Int?
    /// La durée du bloc de temps, en minutes. `nil` pour un bloc sans durée, ou une tâche sans heure.
    public var durationMinutes: Int?

    public init(
        id: UUID = UUID(),
        title: String = "",
        details: String = "",
        dueAt: Date? = nil,
        reminderAt: Date? = nil,
        priority: Priority = .unset,
        status: Status = .todo,
        spaceId: UUID? = nil,
        sourceNoteId: UUID? = nil,
        isFavorite: Bool = false,
        recurrence: Recurrence? = nil,
        recurrenceRule: RecurrenceRule? = nil,
        checklist: [ChecklistItem] = [],
        sortOrder: Double? = nil,
        extraReminders: [Date] = [],
        startMinute: Int? = nil,
        durationMinutes: Int? = nil,
        now: Date = .now
    ) {
        self.id = id
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.title = title
        self.details = details
        self.dueAt = dueAt
        self.reminderAt = reminderAt
        self.priority = priority
        self.status = status
        self.completedAt = nil
        self.spaceId = spaceId
        self.sourceNoteId = sourceNoteId
        self.isFavorite = isFavorite
        self.recurrence = recurrence
        self.recurrenceRule = recurrenceRule
        self.checklist = checklist
        self.sortOrder = sortOrder
        self.extraReminders = extraReminders
        self.startMinute = startMinute
        self.durationMinutes = durationMinutes
    }
}

extension TaskItem: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "task"
}
