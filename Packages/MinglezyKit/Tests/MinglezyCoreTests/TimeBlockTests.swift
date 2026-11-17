import Foundation
import Testing

@testable import MinglezyCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)) ?? .now
}

/// Les blocs de temps (décision D128) : une heure de début et une durée, comptées depuis minuit le jour de l'échéance.
@Suite("Blocs de temps")
struct TimeBlockTests {
    @Test("Le début et la fin sont le jour de l'échéance, à l'heure choisie")
    func startAndEnd() {
        let task = TaskItem(title: "Réunion", dueAt: date(2026, 11, 9), startMinute: 14 * 60 + 30, durationMinutes: 90)
        #expect(task.hasTimeBlock)
        #expect(task.startDate(calendar: calendar) == date(2026, 11, 9, hour: 14, minute: 30))
        #expect(task.endDate(calendar: calendar) == date(2026, 11, 9, hour: 16))
    }

    @Test("Sans durée il n'y a pas de fin, sans échéance ou sans heure il n'y a pas de bloc")
    func incompleteBlocks() {
        #expect(TaskItem(title: "A", dueAt: date(2026, 11, 9), startMinute: 600).endDate(calendar: calendar) == nil)
        let noDay = TaskItem(title: "B", startMinute: 600, durationMinutes: 30)
        #expect(!noDay.hasTimeBlock)
        #expect(noDay.startDate(calendar: calendar) == nil)
        #expect(!TaskItem(title: "C", dueAt: date(2026, 11, 9)).hasTimeBlock)
    }

    @Test("L'heure est enregistrée et relue")
    func persistence() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Dentiste", dueAt: date(2026, 11, 9), startMinute: 9 * 60, durationMinutes: 45)
        try await services.tasks.save(task)
        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.startMinute == 540)
        #expect(stored.durationMinutes == 45)
    }

    @Test("Une tâche existante n'a ni heure ni durée")
    func defaults() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Ancienne", dueAt: date(2026, 11, 9))
        try await services.tasks.save(task)
        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.startMinute == nil)
        #expect(stored.durationMinutes == nil)
    }

    @Test("Déposer la tâche sur un autre jour garde son heure")
    func movingKeepsTheTime() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Sport", dueAt: date(2026, 11, 9), startMinute: 18 * 60, durationMinutes: 60)
        try await services.tasks.save(task)
        try await services.tasks.reschedule(id: task.id, to: date(2026, 11, 12), now: date(2026, 11, 8), calendar: calendar)
        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.startDate(calendar: calendar) == date(2026, 11, 12, hour: 18))
    }

    @Test("Une tâche récurrente garde son heure et sa durée à la prochaine fois")
    func recurrenceKeepsTheTime() {
        let task = TaskItem(
            title: "Yoga", dueAt: date(2026, 11, 9), recurrence: .weekly, startMinute: 7 * 60 + 15, durationMinutes: 60)
        let next = task.rolledForward(now: date(2026, 11, 9, hour: 8), calendar: calendar)
        #expect(next?.dueAt == date(2026, 11, 16))
        #expect(next?.startDate(calendar: calendar) == date(2026, 11, 16, hour: 7, minute: 15))
        #expect(next?.durationMinutes == 60)
    }

    @Test("Un même jour, les tâches avec une heure passent d'abord, dans l'ordre de l'heure")
    func ordering() {
        let day = date(2026, 11, 9)
        var plain = TaskItem(title: "Sans heure", dueAt: day, priority: .high)
        plain.createdAt = date(2026, 11, 1)
        let afternoon = TaskItem(title: "Après-midi", dueAt: day, startMinute: 14 * 60)
        let morning = TaskItem(title: "Matin", dueAt: day, startMinute: 9 * 60)

        let sections = TaskGrouping.sections(
            for: [plain, afternoon, morning], now: date(2026, 11, 9, hour: 7), calendar: calendar)
        #expect(sections.first?.tasks.map(\.title) == ["Matin", "Après-midi", "Sans heure"])
    }

    @Test("Un rappel « avant » est une date ordinaire, avant le début")
    func reminderOffsets() {
        let start = date(2026, 11, 9, hour: 14)
        #expect(ReminderOffset.atStart.date(before: start) == start)
        #expect(ReminderOffset.tenMinutes.date(before: start) == date(2026, 11, 9, hour: 13, minute: 50))
        #expect(ReminderOffset.oneHour.date(before: start) == date(2026, 11, 9, hour: 13))
        #expect(ReminderOffset.oneDay.date(before: start) == date(2026, 11, 8, hour: 14))
    }

    @Test("L'export écrit l'heure et la durée")
    func export() {
        let task = TaskItem(title: "Réunion", dueAt: date(2026, 11, 9), startMinute: 14 * 60 + 30, durationMinutes: 90)
        #expect(TaskExport.markdown([task]) { _ in nil }.contains("à 14:30 pendant 90 min"))
        let csv = TaskExport.csv([task], locale: Locale(identifier: "en_US"), spaceName: { _ in nil }, noteTitle: { _ in nil })
        #expect(csv.contains(",14:30,90"))
    }

    @Test("Sans échéance, l'export n'écrit aucune heure")
    func exportWithoutDay() {
        let task = TaskItem(title: "Orpheline", startMinute: 600, durationMinutes: 30)
        #expect(!TaskExport.markdown([task]) { _ in nil }.contains("pendant"))
    }
}

/// Les événements du Calendrier d'Apple (décision D128) : lecture seule, accès demandé seulement sur demande.
@Suite("Événements du Calendrier")
struct CalendarEventsTests {
    private let morning = CalendarEvent(
        id: "a", title: "Réunion", start: date(2026, 11, 9, hour: 10), end: date(2026, 11, 9, hour: 11))
    private let allDay = CalendarEvent(
        id: "b", title: "Anniversaire", start: date(2026, 11, 9), end: date(2026, 11, 10), isAllDay: true)
    private let nextWeek = CalendarEvent(
        id: "c", title: "Plus tard", start: date(2026, 11, 16, hour: 10), end: date(2026, 11, 16, hour: 11))

    @Test("Avant la demande, rien n'est montré, puis les événements du jour s'affichent, la journée entière d'abord")
    func accessFlow() async {
        let provider = ManualCalendarEvents(access: .notDetermined, events: [morning, allDay, nextWeek])
        let start = date(2026, 11, 9)
        let end = date(2026, 11, 10)
        #expect(provider.access() == .notDetermined)
        #expect(provider.events(from: start, to: end).isEmpty)

        #expect(await provider.requestAccess())
        #expect(provider.access() == .allowed)
        #expect(provider.events(from: start, to: end).map(\.id) == ["b", "a"])
    }

    @Test("Un accès refusé ne montre rien et ne redemande pas")
    func denied() async {
        let provider = ManualCalendarEvents(access: .notDetermined, events: [morning], grantsAccess: false)
        #expect(await provider.requestAccess() == false)
        #expect(provider.access() == .denied)
        #expect(provider.events(from: date(2026, 11, 9), to: date(2026, 11, 10)).isEmpty)
    }

    @Test("Sans Calendrier, l'accès est refusé et la liste vide")
    func none() {
        let provider = NoCalendarEvents()
        #expect(provider.access() == .denied)
        #expect(provider.events(from: date(2026, 11, 9), to: date(2026, 11, 10)).isEmpty)
    }
}
