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

    /// Les prochaines occurrences des tâches qui se répètent, jour par jour (D109).
    ///
    /// Une tâche qui se répète n'a qu'une échéance en base : celle de la prochaine fois (voir `TaskItem.rolledForward`). Les fois
    /// d'après n'existent pas, on les calcule ici pour les montrer dans le calendrier. Chacune est une copie de la tâche à son
    /// jour, calculée depuis l'échéance d'origine comme `rolledForward`, donc un 31 du mois ne glisse pas. Seules comptent les
    /// occurrences de `start` (compris) à `end` (exclu) qui tombent **après aujourd'hui** : le passé d'une tâche qu'on n'a pas
    /// faite est déjà son échéance en retard, pas une série de jours rouges. Une tâche terminée, à la corbeille ou sans
    /// échéance n'en a pas.
    public static func projectedOccurrences(
        of tasks: [TaskItem],
        from start: Date,
        to end: Date,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Date: [TaskItem]] {
        let today = calendar.startOfDay(for: now)
        var grouped: [Date: [TaskItem]] = [:]
        for task in tasks where task.deletedAt == nil && task.status == .todo {
            guard let recurrence = task.recurrence, let due = task.dueAt else { continue }
            var steps = 1
            // Une borne de sécurité, comme `rolledForward` : 10 000 périodes couvrent plus de vingt-sept ans au quotidien.
            while steps <= 10_000, let date = calendar.date(byAdding: recurrence.component, value: steps, to: due), date < end {
                let day = calendar.startOfDay(for: date)
                if day > today, date >= start {
                    var occurrence = task
                    occurrence.dueAt = date
                    occurrence.reminderAt = task.reminderAt.flatMap { calendar.date(byAdding: recurrence.component, value: steps, to: $0) }
                    occurrence.extraReminders = task.extraReminders.compactMap {
                        calendar.date(byAdding: recurrence.component, value: steps, to: $0)
                    }
                    grouped[day, default: []].append(occurrence)
                }
                steps += 1
            }
        }
        return grouped.mapValues { $0.sorted(by: TaskGrouping.isOrderedWithinDay) }
    }
}
