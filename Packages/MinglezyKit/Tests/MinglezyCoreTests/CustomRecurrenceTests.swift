import Foundation
import GRDB
import Testing

@testable import MinglezyCore

/// Un calendrier de France : la semaine commence le lundi, les jours ont leur nom français.
private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    calendar.locale = Locale(identifier: "fr_FR")
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .now
}

private let monday = 2, tuesday = 3, thursday = 5, friday = 6

/// Les répétitions personnalisées (D145). Le 9 novembre 2026 est un lundi.
@Suite("Répétitions personnalisées")
struct CustomRecurrenceTests {
    private func task(_ recurrence: Recurrence, _ rule: RecurrenceRule?, due: Date, reminder: Date? = nil) -> TaskItem {
        TaskItem(title: "Arroser", dueAt: due, reminderAt: reminder, recurrence: recurrence, recurrenceRule: rule)
    }

    private func dues(of task: TaskItem, now: Date, count: Int) -> [Date?] {
        var current = task
        var result: [Date?] = []
        var day = now
        for _ in 0..<count {
            guard let next = current.rolledForward(now: day, calendar: calendar) else {
                result.append(nil)
                break
            }
            result.append(next.dueAt)
            current = next
            day = next.dueAt ?? day
        }
        return result
    }

    @Test("Tous les deux jours, toutes les trois semaines")
    func intervals() {
        let everyOther = task(.daily, RecurrenceRule(interval: 2), due: date(2026, 11, 9))
        #expect(dues(of: everyOther, now: date(2026, 11, 9, hour: 9), count: 3) == [date(2026, 11, 11), date(2026, 11, 13), date(2026, 11, 15)])
        let threeWeeks = task(.weekly, RecurrenceRule(interval: 3), due: date(2026, 11, 9))
        #expect(threeWeeks.rolledForward(now: date(2026, 11, 9, hour: 9), calendar: calendar)?.dueAt == date(2026, 11, 30))
    }

    @Test("Le lundi et le jeudi, puis une semaine sur deux")
    func weekdays() {
        let mondayThursday = task(.weekly, RecurrenceRule(weekdays: [monday, thursday]), due: date(2026, 11, 9))
        #expect(
            dues(of: mondayThursday, now: date(2026, 11, 9, hour: 9), count: 3)
                == [date(2026, 11, 12), date(2026, 11, 16), date(2026, 11, 19)])
        let everyOtherWeek = task(.weekly, RecurrenceRule(interval: 2, weekdays: [monday, thursday]), due: date(2026, 11, 9))
        #expect(
            dues(of: everyOtherWeek, now: date(2026, 11, 9, hour: 9), count: 3)
                == [date(2026, 11, 12), date(2026, 11, 23), date(2026, 11, 26)])
    }

    @Test("Le deuxième mardi et le dernier vendredi du mois")
    func monthlyWeekday() {
        let second = RecurrenceRule.MonthlyWeekday(of: date(2026, 11, 10), calendar: calendar)
        #expect(second == .init(ordinal: 2, weekday: tuesday))
        let secondTuesday = task(.monthly, RecurrenceRule(monthlyWeekday: second), due: date(2026, 11, 10))
        #expect(dues(of: secondTuesday, now: date(2026, 11, 10, hour: 9), count: 2) == [date(2026, 12, 8), date(2027, 1, 12)])

        // Le 30 novembre 2026 est le cinquième lundi du mois, qui n'existe pas tous les mois : il devient « le dernier ».
        let last = RecurrenceRule.MonthlyWeekday(of: date(2026, 11, 30), calendar: calendar)
        #expect(last == .init(ordinal: -1, weekday: monday))
        let lastMonday = task(.monthly, RecurrenceRule(monthlyWeekday: last), due: date(2026, 11, 30))
        #expect(lastMonday.rolledForward(now: date(2026, 11, 30, hour: 9), calendar: calendar)?.dueAt == date(2026, 12, 28))
        #expect(RecurrenceRule.MonthlyWeekday(of: date(2026, 11, 27), calendar: calendar) == .init(ordinal: 4, weekday: friday))
    }

    @Test("Une série qui finit après un nombre de fois, puis se termine")
    func afterCount() {
        let twice = task(.daily, RecurrenceRule(end: .afterCount(2)), due: date(2026, 11, 9))
        let next = twice.rolledForward(now: date(2026, 11, 9, hour: 9), calendar: calendar)
        #expect(next?.dueAt == date(2026, 11, 10))
        #expect(next?.recurrenceRule?.end == .afterCount(1), "L'échéance suivante est la dernière")
        #expect(next?.rolledForward(now: date(2026, 11, 10, hour: 9), calendar: calendar) == nil, "Après la dernière, la tâche se termine")
    }

    @Test("Les fois manquées comptent dans le nombre de fois")
    func missedOccurrencesCount() {
        let threeTimes = task(.daily, RecurrenceRule(end: .afterCount(3)), due: date(2026, 11, 1))
        #expect(threeTimes.rolledForward(now: date(2026, 11, 9, hour: 9), calendar: calendar) == nil)
    }

    @Test("Une série qui finit à une date")
    func onDate() {
        let weeklyUntil = task(.weekly, RecurrenceRule(end: .onDate(date(2026, 11, 20))), due: date(2026, 11, 9))
        let next = weeklyUntil.rolledForward(now: date(2026, 11, 9, hour: 9), calendar: calendar)
        #expect(next?.dueAt == date(2026, 11, 16))
        #expect(next?.rolledForward(now: date(2026, 11, 16, hour: 9), calendar: calendar) == nil, "Le 23 passe la fin")
    }

    @Test("Le rappel suit l'échéance, à la même heure")
    func remindersFollow() {
        let mondayThursday = task(
            .weekly, RecurrenceRule(weekdays: [monday, thursday]), due: date(2026, 11, 9), reminder: date(2026, 11, 9, hour: 9))
        let next = mondayThursday.rolledForward(now: date(2026, 11, 9, hour: 10), calendar: calendar)
        #expect(next?.reminderAt == date(2026, 11, 12, hour: 9))
        let everyOther = task(.daily, RecurrenceRule(interval: 2), due: date(2026, 11, 9), reminder: date(2026, 11, 8, hour: 18))
        #expect(everyOther.rolledForward(now: date(2026, 11, 9, hour: 10), calendar: calendar)?.reminderAt == date(2026, 11, 10, hour: 18))
    }

    @Test("Le calendrier montre les fois à venir de la règle")
    func projection() {
        let mondayThursday = task(.weekly, RecurrenceRule(weekdays: [monday, thursday], end: .afterCount(3)), due: date(2026, 11, 9))
        let shown = TaskCalendar.projectedOccurrences(
            of: [mondayThursday], from: date(2026, 11, 1), to: date(2026, 12, 1), now: date(2026, 11, 9, hour: 9), calendar: calendar)
        #expect(shown.keys.sorted() == [date(2026, 11, 12), date(2026, 11, 16)], "Deux fois après celle de l'échéance, puis la fin")
    }

    @Test("Une règle qui ne précise rien revient à la répétition simple")
    func normalization() {
        #expect(RecurrenceRule().normalized(for: .weekly) == nil)
        #expect(RecurrenceRule(weekdays: [monday]).normalized(for: .monthly) == nil, "Les jours ne servent qu'à la semaine")
        #expect(RecurrenceRule(interval: 500).normalized(for: .daily)?.interval == RecurrenceRule.maximumInterval)
        // Sans règle, rien ne change pour une répétition simple (D61).
        let plain = TaskItem(title: "Arroser", dueAt: date(2026, 1, 31), recurrence: .monthly)
        #expect(plain.rolledForward(now: date(2026, 1, 31, hour: 9), calendar: calendar)?.dueAt == date(2026, 2, 28))
    }

    @Test("La règle s'enregistre en JSON, et un texte illisible ne casse rien")
    func coding() throws {
        let rule = RecurrenceRule(
            interval: 2, weekdays: [monday, thursday], monthlyWeekday: nil, end: .onDate(date(2026, 12, 31)))
        #expect(RecurrenceRule(syncText: RecurrenceRule.syncText(rule)) == rule)
        let counted = RecurrenceRule(monthlyWeekday: .init(ordinal: -1, weekday: friday), end: .afterCount(4))
        #expect(RecurrenceRule(syncText: RecurrenceRule.syncText(counted)) == counted)
        #expect(RecurrenceRule.syncText(nil) == nil)
        #expect(RecurrenceRule(syncText: "pas du JSON") == nil)
        // Ce qu'une version plus récente ajouterait est laissé de côté.
        #expect(RecurrenceRule(syncText: #"{"interval":3,"ordinal":9,"ordinalWeekday":2,"futur":true}"#) == RecurrenceRule(interval: 3))
    }

    @Test("La règle est enregistrée en base avec la tâche")
    func storedInTheDatabase() async throws {
        let services = try AppServices.inMemory()
        let rule = RecurrenceRule(interval: 2, weekdays: [monday, thursday], end: .afterCount(5))
        let saved = task(.weekly, rule, due: date(2026, 11, 9))
        try await services.tasks.save(saved)
        #expect(try await services.tasks.task(id: saved.id)?.recurrenceRule == rule)
    }

    @Test("La migration garde les tâches existantes, sans règle")
    func migration() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        try AppDatabase.migrator.migrate(queue, upTo: "v20-versions-des-notes")
        try queue.write { db in
            try db.execute(
                sql: """
                    INSERT INTO task (id, createdAt, updatedAt, title, details, priority, status, isFavorite, recurrence)
                    VALUES (?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000', 'Arroser', '', 0, 'todo', 0, 'weekly')
                    """, arguments: [UUID()])
        }
        try AppDatabase.migrator.migrate(queue)
        let task = try queue.read { db in try TaskItem.fetchOne(db) }
        #expect(task?.recurrence == .weekly)
        #expect(task?.recurrenceRule == nil)
    }

    @Test("La répétition se dit en une ligne")
    func summary() {
        let rule = RecurrenceRule(interval: 2, weekdays: [thursday, monday], end: .afterCount(5))
        #expect(RecurrenceText.summary(.weekly, rule: rule, calendar: calendar) == "toutes les 2 semaines, lundi et jeudi, encore 5 fois")
        #expect(
            RecurrenceText.summary(.monthly, rule: RecurrenceRule(monthlyWeekday: .init(ordinal: 2, weekday: tuesday)), calendar: calendar)
                == "chaque mois, le deuxième mardi")
        #expect(RecurrenceText.summary(.daily, rule: nil, calendar: calendar) == "chaque jour")
        #expect(RecurrenceText.capitalized("chaque jour") == "Chaque jour")
    }

    @Test("L'export dit la répétition personnalisée en entier")
    func export() {
        let custom = task(.daily, RecurrenceRule(interval: 3), due: date(2026, 11, 9))
        let markdown = TaskExport.markdown([custom]) { _ in nil }
        #expect(markdown.contains("se répète tous les 3 jours"))
    }
}
