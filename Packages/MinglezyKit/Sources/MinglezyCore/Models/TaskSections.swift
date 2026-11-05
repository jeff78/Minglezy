import Foundation

/// Les tâches ouvertes et les dernières tâches terminées.
public struct TaskLists: Sendable, Equatable {
    public var open: [TaskItem]
    public var done: [TaskItem]

    public init(open: [TaskItem] = [], done: [TaskItem] = []) {
        self.open = open
        self.done = done
    }
}

/// Un groupe de tâches ouvertes, selon leur échéance.
public struct TaskSection: Identifiable, Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        case overdue
        case today
        case upcoming
        case noDate
    }

    public let kind: Kind
    public let tasks: [TaskItem]
    public var id: String { String(describing: kind) }
}

public enum TaskGrouping {
    /// Groupes dans l'ordre d'affichage : en retard, aujourd'hui, à venir, sans date.
    /// Les groupes vides n'apparaissent pas. Dans un groupe, les tâches de priorité haute passent
    /// en premier, puis celles dont l'échéance est la plus proche, puis les plus anciennes.
    public static func sections(for open: [TaskItem], now: Date = .now, calendar: Calendar = .current) -> [TaskSection] {
        let startOfToday = calendar.startOfDay(for: now)
        let startOfTomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday

        func kind(of task: TaskItem) -> TaskSection.Kind {
            guard let due = task.dueAt else { return .noDate }
            if due < startOfToday { return .overdue }
            if due < startOfTomorrow { return .today }
            return .upcoming
        }

        let grouped = Dictionary(grouping: open, by: kind(of:))
        let order: [TaskSection.Kind] = [.overdue, .today, .upcoming, .noDate]
        return order.compactMap { kind in
            guard let tasks = grouped[kind], !tasks.isEmpty else { return nil }
            return TaskSection(kind: kind, tasks: tasks.sorted(by: isOrderedBefore))
        }
    }

    /// Les tâches en retard et celles du jour, pour l'accueil.
    public static func dueTodayOrOverdue(_ open: [TaskItem], now: Date = .now, calendar: Calendar = .current) -> [TaskItem] {
        sections(for: open, now: now, calendar: calendar)
            .filter { $0.kind == .overdue || $0.kind == .today }
            .flatMap(\.tasks)
    }

    /// Dans une journée du calendrier : les tâches ouvertes d'abord, puis les terminées, chacune dans l'ordre habituel.
    static func isOrderedWithinDay(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        if (lhs.status == .done) != (rhs.status == .done) { return lhs.status != .done }
        return isOrderedBefore(lhs, rhs)
    }

    private static func isOrderedBefore(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
        switch (lhs.dueAt, rhs.dueAt) {
        case (let left?, let right?) where left != right: return left < right
        case (.some, nil): return true
        case (nil, .some): return false
        default: return lhs.createdAt < rhs.createdAt
        }
    }
}

extension TaskItem {
    /// Tâche créée à partir d'une note. Le titre est celui de la note, ou sa première ligne si elle n'en a pas.
    /// Le reste du texte devient les détails, et la tâche garde le lien vers la note d'origine.
    public init(convertingFrom note: Note, now: Date = .now) {
        let lines =
            note.plainText
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let ownTitle = note.title.trimmingCharacters(in: .whitespacesAndNewlines)

        if ownTitle.isEmpty {
            self.init(
                title: lines.first ?? "",
                details: lines.dropFirst().joined(separator: "\n"),
                spaceId: note.spaceId,
                sourceNoteId: note.id,
                now: now
            )
        } else {
            self.init(
                title: ownTitle,
                details: lines.joined(separator: "\n"),
                spaceId: note.spaceId,
                sourceNoteId: note.id,
                now: now
            )
        }
    }
}
