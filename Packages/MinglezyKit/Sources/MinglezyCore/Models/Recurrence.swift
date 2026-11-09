import Foundation

/// Le rythme d'une tâche qui revient (décision D61). Un rythme simple, sans intervalle personnalisé ni jours choisis.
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
    public func rolledForward(now: Date = .now, calendar: Calendar = .current) -> TaskItem? {
        guard let recurrence, let due = dueAt else { return nil }
        let today = calendar.startOfDay(for: now)
        var steps = 1
        var next = calendar.date(byAdding: recurrence.component, value: steps, to: due)
        // Une borne de sécurité : 10 000 périodes couvrent plus de vingt-sept ans de tâches quotidiennes.
        while let candidate = next, candidate <= today, steps < 10_000 {
            steps += 1
            next = calendar.date(byAdding: recurrence.component, value: steps, to: due)
        }
        guard let next else { return nil }

        var rolled = self
        rolled.dueAt = next
        rolled.reminderAt = reminderAt.flatMap { calendar.date(byAdding: recurrence.component, value: steps, to: $0) }
        // Tous les rappels avancent du même nombre de périodes, à la même heure (D128).
        rolled.extraReminders = extraReminders.compactMap { calendar.date(byAdding: recurrence.component, value: steps, to: $0) }
        rolled.status = .todo
        // Une nouvelle occurrence repart d'une liste à refaire.
        for index in rolled.checklist.indices { rolled.checklist[index].isDone = false }
        rolled.completedAt = nil
        rolled.updatedAt = now
        return rolled
    }
}
