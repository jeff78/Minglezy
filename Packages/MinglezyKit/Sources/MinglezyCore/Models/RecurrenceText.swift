import Foundation

/// Une répétition dite en une ligne (D145), pour l'éditeur et l'export : « toutes les 2 semaines, lundi et jeudi, encore
/// 5 fois ». Le texte commence par une minuscule, pour entrer dans une phrase (« se répète toutes les 2 semaines… ») :
/// `capitalized(_:)` le met en tête de ligne.
public enum RecurrenceText {
    /// La répétition entière. Les noms des jours et le format des dates sont ceux du système.
    public static func summary(_ recurrence: Recurrence, rule: RecurrenceRule?, calendar: Calendar = .current) -> String {
        let rule = rule?.normalized(for: recurrence)
        var parts = [interval(recurrence, every: rule?.interval ?? 1)]
        if let rule {
            if !rule.weekdays.isEmpty {
                let ordered = rule.weekdays.sorted { position($0, calendar) < position($1, calendar) }
                parts.append(ordered.map { calendar.weekdaySymbols[$0 - 1] }.formatted(.list(type: .and)))
            }
            if let monthly = rule.monthlyWeekday {
                parts.append(ordinal(monthly, calendar: calendar))
            }
            switch rule.end {
            case .onDate(let date):
                let day = date.formatted(.dateTime.day().month(.abbreviated).year())
                parts.append(String(localized: "jusqu'au \(day)", bundle: .minglezyCore))
            case .afterCount(let count):
                parts.append(String(localized: "encore \(count) fois", bundle: .minglezyCore))
            case nil:
                break
            }
        }
        return parts.dropFirst().reduce(parts[0]) { line, part in
            String(localized: "\(line), \(part)", bundle: .minglezyCore, comment: "Deux morceaux d'une répétition, séparés")
        }
    }

    /// « chaque semaine », ou « toutes les 3 semaines ».
    public static func interval(_ recurrence: Recurrence, every count: Int) -> String {
        // « chaque semaine » plutôt que « toutes les 1 semaines ». Le pluriel ne sert qu'à partir de 2, ce qui laisse
        // le russe accorder 21 comme 1 (« каждый 21 день »).
        if count == 1 {
            switch recurrence {
            case .daily: return String(localized: "chaque jour", bundle: .minglezyCore)
            case .weekly: return String(localized: "chaque semaine", bundle: .minglezyCore)
            case .monthly: return String(localized: "chaque mois", bundle: .minglezyCore)
            case .yearly: return String(localized: "chaque année", bundle: .minglezyCore)
            }
        }
        switch recurrence {
        case .daily: return String(localized: "tous les \(count) jours", bundle: .minglezyCore)
        case .weekly: return String(localized: "toutes les \(count) semaines", bundle: .minglezyCore)
        case .monthly: return String(localized: "tous les \(count) mois", bundle: .minglezyCore)
        case .yearly: return String(localized: "tous les \(count) ans", bundle: .minglezyCore)
        }
    }

    /// « le deuxième mardi », « le dernier vendredi ».
    public static func ordinal(_ monthly: RecurrenceRule.MonthlyWeekday, calendar: Calendar = .current) -> String {
        let day = calendar.weekdaySymbols[monthly.weekday - 1]
        switch monthly.ordinal {
        case 1: return String(localized: "le premier \(day)", bundle: .minglezyCore)
        case 2: return String(localized: "le deuxième \(day)", bundle: .minglezyCore)
        case 3: return String(localized: "le troisième \(day)", bundle: .minglezyCore)
        case 4: return String(localized: "le quatrième \(day)", bundle: .minglezyCore)
        default: return String(localized: "le dernier \(day)", bundle: .minglezyCore)
        }
    }

    /// « le 15 », le jour du mois d'une échéance.
    public static func dayOfMonth(_ date: Date, calendar: Calendar = .current) -> String {
        String(localized: "le \(calendar.component(.day, from: date)) du mois", bundle: .minglezyCore)
    }

    /// Le texte avec une majuscule en tête, pour une ligne à lui seul.
    public static func capitalized(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased() + text.dropFirst()
    }

    private static func position(_ weekday: Int, _ calendar: Calendar) -> Int {
        (weekday - calendar.firstWeekday + 7) % 7
    }
}
