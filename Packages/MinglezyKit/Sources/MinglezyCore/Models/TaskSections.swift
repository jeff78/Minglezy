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
    /// Les groupes vides n'apparaissent pas. Dans un groupe, les tâches placées à la main passent d'abord (D101), puis les
    /// tâches de priorité haute, puis celles dont l'échéance est la plus proche, puis les plus anciennes.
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

    /// Toutes les tâches ouvertes en une seule liste, comme dans un dossier : les tâches placées à la main d'abord, dans l'ordre
    /// choisi, puis les autres dans l'ordre des groupes (D101).
    public static func folderOrder(for open: [TaskItem], now: Date = .now, calendar: Calendar = .current) -> [TaskItem] {
        let manual = open.filter { $0.sortOrder != nil }.sorted(by: isOrderedBefore)
        let rest = open.filter { $0.sortOrder == nil }
        return manual + sections(for: rest, now: now, calendar: calendar).flatMap(\.tasks)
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

    /// Un même jour, les tâches qui ont une heure passent d'abord, dans l'ordre de leur heure (D128). `nil` quand l'heure ne départage pas.
    private static func isOrderedByTime(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool? {
        guard let left = lhs.dueAt, left == rhs.dueAt else { return nil }
        switch (lhs.startMinute, rhs.startMinute) {
        case (let first?, let second?) where first != second: return first < second
        case (.some, nil): return true
        case (nil, .some): return false
        default: return nil
        }
    }

    private static func isOrderedBefore(_ lhs: TaskItem, _ rhs: TaskItem) -> Bool {
        // Une place choisie à la main l'emporte sur tout le reste, et celles-ci passent avant les tâches jamais déplacées.
        switch (lhs.sortOrder, rhs.sortOrder) {
        case (let left?, let right?) where left != right: return left < right
        case (.some, nil): return true
        case (nil, .some): return false
        default: break
        }
        if let byTime = isOrderedByTime(lhs, rhs) { return byTime }
        if lhs.priority != rhs.priority { return lhs.priority > rhs.priority }
        switch (lhs.dueAt, rhs.dueAt) {
        case (let left?, let right?) where left != right: return left < right
        case (.some, nil): return true
        case (nil, .some): return false
        default: return lhs.createdAt < rhs.createdAt
        }
    }
}
