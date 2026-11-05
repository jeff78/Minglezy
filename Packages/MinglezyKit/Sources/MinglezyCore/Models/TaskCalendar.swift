import Foundation

/// Les tâches posées sur un calendrier mensuel.
public enum TaskCalendar {
    /// Les jours à afficher pour le mois de `date`, complétés par les jours voisins pour former des semaines
    /// entières (de 28 à 42 jours). Chaque jour est un début de journée.
    public static func gridDays(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let month = calendar.dateInterval(of: .month, for: date),
            let lastDay = calendar.date(byAdding: .day, value: -1, to: month.end),
            let firstWeek = calendar.dateInterval(of: .weekOfYear, for: month.start),
            let lastWeek = calendar.dateInterval(of: .weekOfYear, for: lastDay),
            let count = calendar.dateComponents([.day], from: firstWeek.start, to: lastWeek.end).day
        else { return [] }
        return (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: firstWeek.start) }
    }

    /// Les tâches regroupées par jour d'échéance, la clé étant le début de la journée. Dans un jour, les tâches
    /// ouvertes passent avant les terminées. Une tâche sans échéance n'a pas de jour.
    public static func tasksByDay(_ tasks: [TaskItem], calendar: Calendar = .current) -> [Date: [TaskItem]] {
        var grouped: [Date: [TaskItem]] = [:]
        for task in tasks {
            guard let due = task.dueAt else { continue }
            grouped[calendar.startOfDay(for: due), default: []].append(task)
        }
        return grouped.mapValues { $0.sorted(by: TaskGrouping.isOrderedWithinDay) }
    }
}
