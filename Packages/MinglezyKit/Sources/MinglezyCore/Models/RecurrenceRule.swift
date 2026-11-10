import Foundation

/// Une répétition personnalisée (D145), réservée à Minglezy Plus pour la créer ou la changer. Elle précise le rythme simple de
/// `TaskItem.recurrence`, qui reste le jour, la semaine, le mois ou l'année : une ancienne version de l'app, qui ne connaît
/// pas cette règle, garde donc une tâche qui revient au même rythme de base.
///
/// - `interval` : tous les combien de périodes (« toutes les 2 semaines »).
/// - `weekdays` : pour une tâche hebdomadaire, les jours de la semaine où elle revient (1 dimanche, 2 lundi… 7 samedi, comme
///   `Calendar`). Vide, elle revient le même jour que son échéance.
/// - `monthlyWeekday` : pour une tâche mensuelle, « le deuxième mardi » plutôt que « le 15 ». `nil`, elle garde son quantième.
/// - `end` : la fin de la série, à une date ou après un nombre de fois.
public struct RecurrenceRule: Hashable, Sendable {
    public var interval: Int
    public var weekdays: Set<Int>
    public var monthlyWeekday: MonthlyWeekday?
    public var end: End?

    /// « Le deuxième mardi du mois », ou « le dernier » avec `ordinal == -1`.
    public struct MonthlyWeekday: Hashable, Sendable {
        /// 1 à 4, ou -1 pour le dernier du mois.
        public var ordinal: Int
        /// 1 dimanche… 7 samedi.
        public var weekday: Int

        public init(ordinal: Int, weekday: Int) {
            self.ordinal = ordinal
            self.weekday = weekday
        }

        /// Celui de cette date : le 10 novembre 2026, un mardi, est le deuxième mardi du mois. Un jour des sept derniers
        /// du mois qui serait le cinquième devient « le dernier », qui existe tous les mois.
        public init(of date: Date, calendar: Calendar) {
            let day = calendar.component(.day, from: date)
            let rank = (day - 1) / 7 + 1
            self.init(ordinal: rank > 4 ? -1 : rank, weekday: calendar.component(.weekday, from: date))
        }
    }

    public enum End: Hashable, Sendable {
        /// Le dernier jour possible, compris.
        case onDate(Date)
        /// Le nombre de fois qui restent, **celle de l'échéance actuelle comprise**. Il baisse à chaque fois terminée.
        case afterCount(Int)
    }

    /// Le plus grand intervalle proposé.
    public static let maximumInterval = 99
    /// Le plus grand nombre de fois proposé.
    public static let maximumCount = 999

    public init(interval: Int = 1, weekdays: Set<Int> = [], monthlyWeekday: MonthlyWeekday? = nil, end: End? = nil) {
        self.interval = interval
        self.weekdays = weekdays
        self.monthlyWeekday = monthlyWeekday
        self.end = end
    }

    /// La règle ramenée à ce qui a un sens pour ce rythme : les jours de la semaine ne servent qu'à une tâche hebdomadaire,
    /// le jour de la semaine du mois qu'à une mensuelle. Une règle qui ne précise plus rien vaut `nil` : la répétition
    /// simple reste libre et identique à elle-même.
    public func normalized(for recurrence: Recurrence) -> RecurrenceRule? {
        var rule = self
        rule.interval = min(max(interval, 1), Self.maximumInterval)
        rule.weekdays = recurrence == .weekly ? weekdays.filter { (1...7).contains($0) } : []
        if recurrence != .monthly { rule.monthlyWeekday = nil }
        if case .afterCount(let count) = end { rule.end = .afterCount(min(max(count, 1), Self.maximumCount)) }
        return rule == RecurrenceRule() ? nil : rule
    }

    /// Vrai si les fois se suivent à pas réguliers depuis l'échéance (tous les N jours, semaines, mois ou ans), sans jours
    /// choisis. Les rappels avancent alors d'autant de périodes, comme pour une répétition simple (D61).
    var isRegular: Bool { weekdays.isEmpty && monthlyWeekday == nil }
}

// MARK: - Enregistrement

/// En JSON dans la colonne `recurrenceRule` et dans la synchronisation. Une règle illisible ou venue d'une version plus
/// récente se lit sans ce qu'elle ne comprend pas : au pire, la tâche revient au rythme simple.
extension RecurrenceRule: Codable {
    private enum CodingKeys: String, CodingKey {
        case interval, weekdays, ordinal, ordinalWeekday, until, remaining
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        interval = (try? container.decodeIfPresent(Int.self, forKey: .interval)) ?? 1
        weekdays = Set((try? container.decodeIfPresent([Int].self, forKey: .weekdays)) ?? [])
        if let ordinal = try? container.decodeIfPresent(Int.self, forKey: .ordinal),
            let weekday = try? container.decodeIfPresent(Int.self, forKey: .ordinalWeekday),
            ordinal == -1 || (1...4).contains(ordinal), (1...7).contains(weekday)
        {
            monthlyWeekday = MonthlyWeekday(ordinal: ordinal, weekday: weekday)
        } else {
            monthlyWeekday = nil
        }
        // Les dates sont des secondes depuis 1970, pour ne dépendre d'aucune stratégie d'encodage.
        if let until = try? container.decodeIfPresent(Double.self, forKey: .until) {
            end = .onDate(Date(timeIntervalSince1970: until))
        } else if let remaining = try? container.decodeIfPresent(Int.self, forKey: .remaining), remaining >= 1 {
            end = .afterCount(remaining)
        } else {
            end = nil
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if interval != 1 { try container.encode(interval, forKey: .interval) }
        if !weekdays.isEmpty { try container.encode(weekdays.sorted(), forKey: .weekdays) }
        if let monthlyWeekday {
            try container.encode(monthlyWeekday.ordinal, forKey: .ordinal)
            try container.encode(monthlyWeekday.weekday, forKey: .ordinalWeekday)
        }
        switch end {
        case .onDate(let date): try container.encode(date.timeIntervalSince1970, forKey: .until)
        case .afterCount(let count): try container.encode(count, forKey: .remaining)
        case nil: break
        }
    }

    /// Le texte envoyé à iCloud, `nil` sans règle.
    public static func syncText(_ rule: RecurrenceRule?) -> String? {
        guard let rule, let data = try? JSONEncoder().encode(rule) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// La règle reçue d'iCloud, `nil` si le texte manque ou ne se lit pas.
    public init?(syncText: String?) {
        guard let data = syncText?.data(using: .utf8), let rule = try? JSONDecoder().decode(RecurrenceRule.self, from: data) else {
            return nil
        }
        self = rule
    }
}

// MARK: - Les fois de la série

/// Une fois de la série : sa date, et de combien de périodes elle suit l'échéance quand la série est régulière.
struct RecurrenceOccurrence {
    let date: Date
    let periods: Int
}

/// Les fois qui suivent une échéance, dans l'ordre (D61, D145). Chacune se calcule depuis l'échéance donnée, pas depuis la
/// précédente, donc un 31 du mois ne glisse pas pendant le calcul. La série s'arrête à sa fin, ou après 10 000 périodes, une
/// borne de sécurité qui couvre plus de vingt-sept ans au quotidien.
struct RecurrenceSeries: Sequence, IteratorProtocol {
    private let recurrence: Recurrence
    private let rule: RecurrenceRule
    private let due: Date
    private let calendar: Calendar
    private var period = 0
    private var pending: [RecurrenceOccurrence] = []
    /// Les fois qui restent à donner quand la série finit après un nombre de fois.
    private var remaining: Int?

    init(recurrence: Recurrence, rule: RecurrenceRule?, due: Date, calendar: Calendar) {
        self.recurrence = recurrence
        self.rule = rule?.normalized(for: recurrence) ?? RecurrenceRule()
        self.due = due
        self.calendar = calendar
        // L'échéance actuelle compte pour une des fois.
        if case .afterCount(let count) = self.rule.end { remaining = count - 1 }
    }

    mutating func next() -> RecurrenceOccurrence? {
        if let remaining, remaining <= 0 { return nil }
        while pending.isEmpty {
            guard period <= 10_000 else { return nil }
            pending = candidates(inPeriod: period).filter { $0.date > due }
            period += 1
        }
        let occurrence = pending.removeFirst()
        if case .onDate(let last) = rule.end, calendar.startOfDay(for: occurrence.date) > calendar.startOfDay(for: last) {
            pending = []
            period = .max
            return nil
        }
        if let remaining { self.remaining = remaining - 1 }
        return occurrence
    }

    /// Les dates de la période `period` : la période de l'échéance est la numéro 0, la suivante dans la série est `interval`
    /// périodes plus loin.
    private func candidates(inPeriod period: Int) -> [RecurrenceOccurrence] {
        let steps = period * rule.interval
        if !rule.weekdays.isEmpty {
            // Les jours choisis de la semaine `steps`, dans l'ordre de la semaine de la région.
            let duePosition = position(ofWeekday: calendar.component(.weekday, from: due))
            return rule.weekdays.map(position(ofWeekday:)).sorted().compactMap { position in
                calendar.date(byAdding: .day, value: steps * 7 + position - duePosition, to: due)
                    .map { RecurrenceOccurrence(date: $0, periods: steps) }
            }
        }
        if let monthly = rule.monthlyWeekday {
            guard let month = calendar.date(byAdding: .month, value: steps, to: due),
                let date = date(of: monthly, inMonthOf: month)
            else { return [] }
            return [RecurrenceOccurrence(date: date, periods: steps)]
        }
        guard steps > 0, let date = calendar.date(byAdding: recurrence.component, value: steps, to: due) else { return [] }
        return [RecurrenceOccurrence(date: date, periods: steps)]
    }

    /// La place d'un jour dans la semaine de la région : 0 pour le lundi en France, pour le dimanche aux États-Unis.
    private func position(ofWeekday weekday: Int) -> Int {
        (weekday - calendar.firstWeekday + 7) % 7
    }

    /// « Le deuxième mardi » du mois de `month`, à l'heure de l'échéance.
    private func date(of monthly: RecurrenceRule.MonthlyWeekday, inMonthOf month: Date) -> Date? {
        guard let days = calendar.range(of: .day, in: .month, for: month),
            let first = calendar.date(from: calendar.dateComponents([.year, .month], from: month))
        else { return nil }
        let matching = days.compactMap { day -> Date? in
            guard let date = calendar.date(byAdding: .day, value: day - 1, to: first) else { return nil }
            return calendar.component(.weekday, from: date) == monthly.weekday ? date : nil
        }
        let day = monthly.ordinal == -1 ? matching.last : matching.dropFirst(monthly.ordinal - 1).first
        guard let day else { return nil }
        // L'heure de l'échéance (minuit pour une échéance simple) est gardée.
        let time = due.timeIntervalSince(calendar.startOfDay(for: due))
        return day.addingTimeInterval(time)
    }

    /// Déplace un rappel avec l'échéance. Une série régulière l'avance d'autant de périodes, comme avant (D61). Une série
    /// à jours choisis l'avance d'autant de jours que l'échéance, à la même heure.
    func move(_ date: Date, to occurrence: RecurrenceOccurrence) -> Date? {
        if rule.isRegular {
            return calendar.date(byAdding: recurrence.component, value: occurrence.periods, to: date)
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: due), to: calendar.startOfDay(for: occurrence.date)).day ?? 0
        return calendar.date(byAdding: .day, value: days, to: date)
    }

    /// La règle de la fois suivante : une série qui finit après un nombre de fois a une fois de moins à chaque pas.
    func rule(after taken: Int) -> RecurrenceRule? {
        guard case .afterCount(let count) = rule.end else { return rule.normalized(for: recurrence) }
        var next = rule
        next.end = .afterCount(Swift.max(count - taken, 1))
        return next.normalized(for: recurrence)
    }
}
