import Foundation
import Testing

@testable import MinglezyCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .now
}

/// Samedi 7 novembre 2026, 12 h 28 : la date de la capture de Jeff.
private let now = date(2026, 11, 7, hour: 12)

@Suite("Prochaines fois des tâches récurrentes dans le calendrier (D109)")
struct ProjectedOccurrenceTests {
    private func projected(_ tasks: [TaskItem], from start: Date = date(2026, 10, 26), to end: Date = date(2026, 12, 7)) -> [Date: [TaskItem]] {
        TaskCalendar.projectedOccurrences(of: tasks, from: start, to: end, now: now, calendar: calendar)
    }

    @Test("Une tâche hebdomadaire du 9 revient les 16, 23 et 30, mais pas le 9 lui-même")
    func weeklyRepeats() {
        let task = TaskItem(title: "Test récursif", dueAt: date(2026, 11, 9), recurrence: .weekly)
        let days = projected([task])
        #expect(days.keys.sorted() == [date(2026, 11, 16), date(2026, 11, 23), date(2026, 11, 30)])
        #expect(days[date(2026, 11, 16)]?.first?.id == task.id)
    }

    @Test("Une tâche sans répétition, terminée, à la corbeille ou sans échéance n'a pas de prochaine fois")
    func nothingToProject() {
        var done = TaskItem(title: "Fait", dueAt: date(2026, 11, 9), recurrence: .weekly)
        done.status = .done
        var trashed = TaskItem(title: "Jetée", dueAt: date(2026, 11, 9), recurrence: .weekly)
        trashed.deletedAt = now
        let plain = TaskItem(title: "Une fois", dueAt: date(2026, 11, 9))
        let undated = TaskItem(title: "Sans date", recurrence: .daily)
        #expect(projected([done, trashed, plain, undated]).isEmpty)
    }

    @Test("Une tâche en retard ne remplit pas le passé : ses prochaines fois commencent demain")
    func overdueStartsAfterToday() {
        let task = TaskItem(title: "Arroser", dueAt: date(2026, 11, 1), recurrence: .daily)
        let days = projected([task], from: date(2026, 11, 1), to: date(2026, 11, 11))
        #expect(days.keys.sorted().first == date(2026, 11, 8))
        #expect(days.count == 3)
    }

    @Test("Une tâche dont l'échéance précède la période revient dedans")
    func startsBeforeWindow() {
        let task = TaskItem(title: "Mensuelle", dueAt: date(2026, 10, 15), recurrence: .monthly)
        #expect(projected([task]).keys.sorted() == [date(2026, 11, 15), date(2026, 12, 15)].filter { $0 < date(2026, 12, 7) })
    }

    @Test("Un 31 du mois ne glisse pas d'un mois à l'autre")
    func monthEndDoesNotDrift() {
        let task = TaskItem(title: "Loyer", dueAt: date(2026, 10, 31), recurrence: .monthly)
        let days = projected([task], from: date(2026, 11, 1), to: date(2027, 2, 1))
        // Novembre n'a que 30 jours : le calendrier retombe sur le 30, et janvier retrouve le 31.
        #expect(days.keys.sorted() == [date(2026, 11, 30), date(2026, 12, 31), date(2027, 1, 31)])
    }

    @Test("Le rappel avance du même nombre de périodes, à la même heure")
    func reminderMoves() {
        let task = TaskItem(title: "Appeler", dueAt: date(2026, 11, 9), reminderAt: date(2026, 11, 9, hour: 8), recurrence: .weekly)
        #expect(projected([task])[date(2026, 11, 16)]?.first?.reminderAt == date(2026, 11, 16, hour: 8))
    }
}

@Suite("Trier les dossiers (D109)")
struct SpaceSortTests {
    private let alpha = Space(name: "Alpha", now: date(2026, 11, 3))
    private let beta = Space(name: "Beta", now: date(2026, 11, 1))
    private let gamma = Space(name: "gamma", now: date(2026, 11, 2))

    @Test("Par nom, de A à Z puis de Z à A, sans tenir compte de la casse")
    func byName() {
        #expect(SpaceSort(key: .name).sorted([gamma, alpha, beta]).map(\.name) == ["Alpha", "Beta", "gamma"])
        #expect(SpaceSort(key: .name, ascending: false).sorted([gamma, alpha, beta]).map(\.name) == ["gamma", "Beta", "Alpha"])
    }

    @Test("Par date de création, du plus récent par défaut")
    func byCreation() {
        #expect(SpaceSort(key: .created).sorted([gamma, alpha, beta]).map(\.name) == ["Alpha", "gamma", "Beta"])
        #expect(SpaceSort(key: .created, ascending: true).sorted([gamma, alpha, beta]).map(\.name) == ["Beta", "gamma", "Alpha"])
    }

    @Test("Par date de modification")
    func byModification() {
        var touched = beta
        touched.updatedAt = date(2026, 11, 6)
        #expect(SpaceSort(key: .modified).sorted([alpha, touched, gamma]).first?.name == "Beta")
    }

    @Test("Deux dossiers à égalité gardent toujours le même ordre")
    func tiesAreStable() {
        let first = Space(name: "Même", now: date(2026, 11, 1))
        let second = Space(name: "Même", now: date(2026, 11, 1))
        let sort = SpaceSort(key: .created)
        #expect(sort.sorted([first, second]).map(\.id) == sort.sorted([second, first]).map(\.id))
    }

    @Test("Le tri se retient en JSON")
    func roundTrip() throws {
        let sort = SpaceSort(key: .modified, ascending: true)
        #expect(try JSONDecoder().decode(SpaceSort.self, from: JSONEncoder().encode(sort)) == sort)
    }
}

@Suite("Supprimer plusieurs tâches d'un coup (D110)")
struct TrashManyTasksTests {
    @Test("Les tâches choisies partent à la corbeille, les autres restent, et leurs rappels s'éteignent")
    func trashesChosenOnly() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let first = TaskItem(title: "Une", reminderAt: date(2026, 11, 9, hour: 9))
        let second = TaskItem(title: "Deux")
        let kept = TaskItem(title: "Gardée")
        for task in [first, second, kept] { try await services.tasks.save(task) }

        try await services.tasks.trash(ids: [first.id, second.id], now: now)

        #expect(try await services.tasks.task(id: first.id)?.deletedAt == now)
        #expect(try await services.tasks.task(id: second.id)?.deletedAt == now)
        #expect(try await services.tasks.task(id: kept.id)?.deletedAt == nil)
        #expect(spy.calls.contains { $0.id == first.id && $0.deletedAt != nil })
    }
}
