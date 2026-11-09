import Foundation

/// Les critères d'une liste intelligente de tâches (décision D128). Un filtre vide garde toutes les tâches ouvertes.
/// Les critères se cumulent : une tâche doit tous les remplir. Ce sont aussi les règles d'une `SmartTaskList`.
public struct TaskFilter: Codable, Sendable, Equatable, Hashable {
    /// Quelles tâches on regarde : les ouvertes (par défaut), les terminées ou les deux.
    public enum State: String, Codable, Sendable, CaseIterable {
        case open, done, all
    }

    /// L'échéance demandée.
    public enum Due: String, Codable, Sendable, CaseIterable {
        /// Échéance avant aujourd'hui.
        case overdue
        /// Échéance aujourd'hui.
        case today
        /// Échéance dans les sept jours qui viennent, aujourd'hui compris.
        case week
        /// Pas d'échéance.
        case none
    }

    public var state: State = .open
    /// Les priorités acceptées. Vide veut dire « toutes ». `unset` (aucune) peut être choisie comme les autres.
    public var priorities: Set<TaskItem.Priority> = []
    /// Le dossier demandé, avec ses sous-dossiers.
    public var spaceId: UUID?
    public var due: Due?
    public var favoriteOnly = false
    public var hasReminder = false
    public var hasTimeBlock = false
    public var recurringOnly = false

    public init() {}

    /// Vrai si aucun critère n'est posé (l'état « ouvertes » est le réglage de départ, pas un critère).
    public var isEmpty: Bool {
        self == TaskFilter()
    }

    /// Le nombre de critères posés, pour l'afficher sur le bouton de filtre.
    public var activeCount: Int {
        [
            state != .open, !priorities.isEmpty, spaceId != nil, due != nil, favoriteOnly, hasReminder, hasTimeBlock, recurringOnly,
        ].filter { $0 }.count
    }

    public func matches(_ task: TaskItem, tree: SpaceTree, now: Date = .now, calendar: Calendar = .current) -> Bool {
        task.deletedAt == nil && matchesState(task) && matchesFlags(task)
            && matchesFolder(task, tree: tree) && matchesDue(task, now: now, calendar: calendar)
    }

    private func matchesState(_ task: TaskItem) -> Bool {
        switch state {
        case .open: task.status == .todo
        case .done: task.status == .done
        case .all: true
        }
    }

    /// La priorité, le favori, le rappel, l'heure et la répétition.
    private func matchesFlags(_ task: TaskItem) -> Bool {
        if !priorities.isEmpty, !priorities.contains(task.priority) { return false }
        if favoriteOnly, !task.isFavorite { return false }
        if hasReminder, task.reminders.isEmpty { return false }
        if hasTimeBlock, !task.hasTimeBlock { return false }
        if recurringOnly, task.recurrence == nil { return false }
        return true
    }

    private func matchesFolder(_ task: TaskItem, tree: SpaceTree) -> Bool {
        guard let spaceId else { return true }
        // Un dossier supprimé ne contient plus rien : mieux vaut une liste vide qu'un filtre qui n'en est plus un.
        guard tree.space(id: spaceId) != nil, let taskSpace = task.spaceId else { return false }
        return taskSpace == spaceId || tree.children(of: spaceId).contains(where: { $0.id == taskSpace })
    }

    private func matchesDue(_ task: TaskItem, now: Date, calendar: Calendar) -> Bool {
        guard let due else { return true }
        let today = calendar.startOfDay(for: now)
        switch due {
        case .none:
            return task.dueAt == nil
        case .overdue:
            return task.dueAt.map { $0 < today } ?? false
        case .today:
            return task.dueAt.map { calendar.isDate($0, inSameDayAs: today) } ?? false
        case .week:
            let end = calendar.date(byAdding: .day, value: 7, to: today) ?? today
            return task.dueAt.map { $0 >= today && $0 < end } ?? false
        }
    }

    /// Les tâches qui répondent aux critères, dans l'ordre d'une liste de tâches : celles placées à la main d'abord, puis les
    /// groupes d'échéance (D101). Les terminées viennent après les ouvertes, la plus récente d'abord.
    public func apply(to tasks: [TaskItem], tree: SpaceTree, now: Date = .now, calendar: Calendar = .current) -> [TaskItem] {
        let kept = tasks.filter { matches($0, tree: tree, now: now, calendar: calendar) }
        let open = TaskGrouping.folderOrder(for: kept.filter { $0.status == .todo }, now: now, calendar: calendar)
        let done = kept.filter { $0.status == .done }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        return open + done
    }

    // MARK: - Enregistrement

    private enum CodingKeys: String, CodingKey {
        case state, priorities, spaceId, due, favoriteOnly, hasReminder, hasTimeBlock, recurringOnly
    }

    /// Un champ absent ou inconnu (venu d'une version plus récente) vaut « pas de critère ».
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        state = (try? container.decodeIfPresent(State.self, forKey: .state)) ?? .open
        let raw = (try? container.decodeIfPresent([Int].self, forKey: .priorities)) ?? []
        priorities = Set(raw.compactMap(TaskItem.Priority.init(rawValue:)))
        spaceId = try? container.decodeIfPresent(UUID.self, forKey: .spaceId)
        due = (try? container.decodeIfPresent(Due.self, forKey: .due)) ?? nil
        favoriteOnly = (try? container.decodeIfPresent(Bool.self, forKey: .favoriteOnly)) ?? false
        hasReminder = (try? container.decodeIfPresent(Bool.self, forKey: .hasReminder)) ?? false
        hasTimeBlock = (try? container.decodeIfPresent(Bool.self, forKey: .hasTimeBlock)) ?? false
        recurringOnly = (try? container.decodeIfPresent(Bool.self, forKey: .recurringOnly)) ?? false
    }

    /// Seuls les critères posés sont écrits.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if state != .open { try container.encode(state, forKey: .state) }
        if !priorities.isEmpty { try container.encode(priorities.map(\.rawValue).sorted(), forKey: .priorities) }
        try container.encodeIfPresent(spaceId, forKey: .spaceId)
        try container.encodeIfPresent(due, forKey: .due)
        if favoriteOnly { try container.encode(true, forKey: .favoriteOnly) }
        if hasReminder { try container.encode(true, forKey: .hasReminder) }
        if hasTimeBlock { try container.encode(true, forKey: .hasTimeBlock) }
        if recurringOnly { try container.encode(true, forKey: .recurringOnly) }
    }

    var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    init(json: String) {
        self = (try? JSONDecoder().decode(TaskFilter.self, from: Data(json.utf8))) ?? TaskFilter()
    }
}
