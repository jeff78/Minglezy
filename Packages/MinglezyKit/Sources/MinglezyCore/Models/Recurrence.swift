import Foundation

/// Le rythme d'une tâche qui revient (décision D61). Une répétition personnalisée (`RecurrenceRule`, D145) le précise :
/// un intervalle, des jours choisis ou une fin.
public enum Recurrence: String, Codable, Sendable, CaseIterable {
    case daily
    case weekly
    case monthly
    case yearly

    var component: Calendar.Component {
        switch self {
        case .daily: .day
        case .weekly: .weekOfYear
        case .monthly: .month
        case .yearly: .year
        }
    }
}

extension TaskItem {
    /// La tâche une fois terminée, si elle se répète : elle reste à faire et passe à sa prochaine échéance.
    /// `nil` si elle ne se répète pas ou n'a pas d'échéance, auquel cas elle se termine comme une tâche ordinaire.
    ///
    /// La prochaine échéance est la première de la série qui tombe après aujourd'hui : une tâche quotidienne en retard
    /// de trois jours, terminée aujourd'hui, revient demain et non hier. Chaque échéance se calcule depuis l'échéance
    /// d'origine, pas depuis la précédente, donc un 31 du mois ne glisse pas pendant le calcul. Le rappel avance du même
    /// nombre de périodes, à la même heure.
    ///
    /// Une répétition personnalisée (D145) suit sa règle. Les fois sautées parce qu'elles sont passées comptent dans une
    /// série qui finit après un nombre de fois. Une série finie, à sa date ou à son nombre de fois, ne revient plus : la tâche
    /// se termine comme une autre.
    public func rolledForward(now: Date = .now, calendar: Calendar = .current) -> TaskItem? {
        guard let recurrence, let due = dueAt else { return nil }
        let today = calendar.startOfDay(for: now)
        var series = RecurrenceSeries(recurrence: recurrence, rule: recurrenceRule, due: due, calendar: calendar)
        var taken = 0
        var found: RecurrenceOccurrence?
        while let occurrence = series.next() {
            taken += 1
            if occurrence.date > today {
                found = occurrence
                break
            }
        }
        guard let next = found else { return nil }

        var rolled = self
        rolled.dueAt = next.date
        rolled.recurrenceRule = series.rule(after: taken)
        rolled.reminderAt = reminderAt.flatMap { series.move($0, to: next) }
        // Tous les rappels avancent avec l'échéance, à la même heure (D128).
        rolled.extraReminders = extraReminders.compactMap { series.move($0, to: next) }
        rolled.status = .todo
        // Une nouvelle occurrence repart d'une liste à refaire.
        for index in rolled.checklist.indices { rolled.checklist[index].isDone = false }
        rolled.completedAt = nil
        rolled.updatedAt = now
        return rolled
    }

    /// La fois qui vient d'être faite d'une tâche qui se répète, écrite comme une tâche terminée ordinaire (D178) : même titre,
    /// mêmes détails, même dossier, même priorité, même liste telle qu'elle était cochée, et l'échéance de cette fois.
    /// Elle ne se répète pas, ne sonne pas et ne vient d'aucune note, pour ne pas compter deux fois la même tâche
    /// dans une note, un rappel ou la série. Rouvrir cette copie ne fait pas reculer la série.
    public func finishedOccurrence(now: Date = .now) -> TaskItem {
        var copy = TaskItem(
            title: title,
            details: details,
            dueAt: dueAt,
            priority: priority,
            status: .done,
            spaceId: spaceId,
            checklist: checklist,
            startMinute: startMinute,
            durationMinutes: durationMinutes,
            now: now
        )
        copy.completedAt = now
        return copy
    }
}
