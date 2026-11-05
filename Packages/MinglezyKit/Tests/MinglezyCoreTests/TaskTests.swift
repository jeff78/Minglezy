import Foundation
import Testing

@testable import MinglezyCore

/// Faux planificateur : garde la trace des tâches synchronisées.
final class SpyScheduler: ReminderScheduling, @unchecked Sendable {
    private let lock = NSLock()
    private var synced: [TaskItem] = []
    var permission = true

    var calls: [TaskItem] {
        lock.withLock { synced }
    }

    func requestPermission() async -> Bool { permission }
    func isPermissionDenied() async -> Bool { !permission }
    func sync(_ task: TaskItem) async {
        lock.withLock { synced.append(task) }
    }
}

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    return calendar
}()

/// Mardi 3 novembre 2026, 15 h.
private let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 3, hour: 15)) ?? .now

private func day(_ offset: Int, hour: Int = 0) -> Date {
    let start = calendar.startOfDay(for: now)
    let date = calendar.date(byAdding: .day, value: offset, to: start) ?? start
    return calendar.date(byAdding: .hour, value: hour, to: date) ?? date
}

@Suite("Regroupement des tâches")
struct TaskGroupingTests {
    @Test("Les tâches se rangent selon leur échéance")
    func groupsByDueDate() {
        let late = TaskItem(title: "En retard", dueAt: day(-2))
        let today = TaskItem(title: "Aujourd'hui", dueAt: day(0))
        let tomorrow = TaskItem(title: "Demain", dueAt: day(1))
        let none = TaskItem(title: "Sans date")

        let sections = TaskGrouping.sections(for: [none, tomorrow, today, late], now: now, calendar: calendar)

        #expect(sections.map(\.kind) == [.overdue, .today, .upcoming, .noDate])
        #expect(sections.map { $0.tasks.map(\.title) } == [["En retard"], ["Aujourd'hui"], ["Demain"], ["Sans date"]])
    }

    @Test("Une tâche d'aujourd'hui dont l'heure est passée n'est pas en retard")
    func todayIsNotOverdue() {
        let task = TaskItem(title: "Ce matin", dueAt: day(0, hour: 8))
        #expect(TaskGrouping.sections(for: [task], now: now, calendar: calendar).map(\.kind) == [.today])
    }

    @Test("Les groupes vides n'apparaissent pas")
    func emptyGroupsAreOmitted() {
        let sections = TaskGrouping.sections(for: [TaskItem(title: "Seule")], now: now, calendar: calendar)
        #expect(sections.map(\.kind) == [.noDate])
        #expect(TaskGrouping.sections(for: [], now: now, calendar: calendar).isEmpty)
    }

    @Test("Dans un groupe, on classe par priorité (haute, moyenne, aucune, basse), puis par échéance")
    func ordering() {
        let high = TaskItem(title: "A", dueAt: day(9), priority: .high)
        let medium = TaskItem(title: "B", dueAt: day(8), priority: .medium)
        let unsetSoon = TaskItem(title: "C", dueAt: day(2), priority: .unset)
        let unsetLater = TaskItem(title: "D", dueAt: day(5), priority: .unset)
        let low = TaskItem(title: "E", dueAt: day(1), priority: .low)

        let section = TaskGrouping.sections(
            for: [low, unsetLater, medium, high, unsetSoon],
            now: now,
            calendar: calendar
        )[0]
        #expect(section.tasks.map(\.title) == ["A", "B", "C", "D", "E"])
    }

    @Test("L'accueil montre les tâches en retard puis celles du jour")
    func homeList() {
        let late = TaskItem(title: "Retard", dueAt: day(-1))
        let today = TaskItem(title: "Jour", dueAt: day(0))
        let later = TaskItem(title: "Plus tard", dueAt: day(3))
        let list = TaskGrouping.dueTodayOrOverdue([later, today, late], now: now, calendar: calendar)
        #expect(list.map(\.title) == ["Retard", "Jour"])
    }
}

@Suite("Conversion d'une note en tâche")
struct TaskConversionTests {
    @Test("Le titre de la note devient le titre de la tâche, le texte devient les détails")
    func usesNoteTitle() {
        var note = Note(title: "Appeler le dentiste")
        note.setBlocks([NoteBlock(text: "Demander un rendez-vous"), NoteBlock(kind: .bullet, text: "Avant fin novembre")])
        let task = TaskItem(convertingFrom: note)

        #expect(task.title == "Appeler le dentiste")
        #expect(task.details == "Demander un rendez-vous\nAvant fin novembre")
        #expect(task.sourceNoteId == note.id)
        #expect(task.status == .todo)
    }

    @Test("Sans titre, la première ligne devient le titre")
    func usesFirstLine() {
        var note = Note()
        note.setBlocks([NoteBlock(text: "Acheter du pain"), NoteBlock(text: "Et du lait")])
        let task = TaskItem(convertingFrom: note)

        #expect(task.title == "Acheter du pain")
        #expect(task.details == "Et du lait")
    }

    @Test("La tâche garde l'espace de la note")
    func keepsSpace() {
        let spaceId = UUID()
        let task = TaskItem(convertingFrom: Note(title: "Idée", spaceId: spaceId))
        #expect(task.spaceId == spaceId)
    }
}

@Suite("Rappels")
struct ReminderPlanTests {
    @Test("Une tâche ouverte avec un rappel futur sonne à cette date")
    func futureReminder() {
        let task = TaskItem(title: "RDV", reminderAt: day(1, hour: 9))
        #expect(ReminderPlan.fireDate(for: task, now: now) == day(1, hour: 9))
    }

    @Test("Pas de notification pour un rappel passé, une tâche terminée, supprimée ou sans rappel")
    func noFireDate() {
        #expect(ReminderPlan.fireDate(for: TaskItem(title: "Passé", reminderAt: day(0, hour: 8)), now: now) == nil)
        #expect(ReminderPlan.fireDate(for: TaskItem(title: "Sans rappel"), now: now) == nil)

        var done = TaskItem(title: "Fait", reminderAt: day(1, hour: 9))
        done.status = .done
        #expect(ReminderPlan.fireDate(for: done, now: now) == nil)

        var trashed = TaskItem(title: "Supprimée", reminderAt: day(1, hour: 9))
        trashed.deletedAt = now
        #expect(ReminderPlan.fireDate(for: trashed, now: now) == nil)
    }
}

@Suite("Tâches en base")
struct TaskRepositoryTests {
    @Test("Une tâche enregistrée est relue avec tous ses champs")
    func saveAndFetch() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(
            title: "Rendre le dossier",
            details: "Version finale",
            dueAt: day(2),
            reminderAt: day(2, hour: 9),
            priority: .high,
            sourceNoteId: UUID(),
            now: day(0)
        )
        try await services.tasks.save(task)

        #expect(try await services.tasks.task(id: task.id) == task)
    }

    @Test("Chaque enregistrement met à jour la notification du rappel")
    func saveSyncsReminder() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let task = TaskItem(title: "RDV", reminderAt: day(1, hour: 9))

        try await services.tasks.save(task)

        #expect(spy.calls.map(\.id) == [task.id])
        #expect(spy.calls.first?.reminderAt == day(1, hour: 9))
    }

    @Test("Terminer une tâche la déplace dans les terminées et retire son rappel")
    func completeTask() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let task = TaskItem(title: "À faire", reminderAt: day(1, hour: 9))
        try await services.tasks.save(task)

        try await services.tasks.setDone(true, id: task.id, now: now)

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.status == .done)
        #expect(stored.completedAt == now)
        #expect(spy.calls.last?.status == .done)
        #expect(ReminderPlan.fireDate(for: try #require(spy.calls.last), now: now) == nil)

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.open.isEmpty)
        #expect(lists.done.map(\.id) == [task.id])
    }

    @Test("Rouvrir une tâche efface sa date de fin")
    func reopenTask() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Reprise")
        try await services.tasks.save(task)
        try await services.tasks.setDone(true, id: task.id, now: now)
        try await services.tasks.setDone(false, id: task.id, now: now)

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.status == .todo)
        #expect(stored.completedAt == nil)
    }

    @Test("Supprimer garde la tâche en base, la retire des listes et de la notification")
    func trashTask() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let task = TaskItem(title: "À jeter", reminderAt: day(1, hour: 9))
        try await services.tasks.save(task)
        try await services.tasks.trash(id: task.id, now: now)

        #expect(try await services.tasks.task(id: task.id)?.deletedAt == now)
        #expect(ReminderPlan.fireDate(for: try #require(spy.calls.last), now: now) == nil)

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.open.isEmpty && lists.done.isEmpty)
    }

    @Test("Les terminées sont limitées et les plus récentes d'abord")
    func doneListIsLimited() async throws {
        let services = try AppServices.inMemory()
        for index in 0..<5 {
            let task = TaskItem(title: "Tâche \(index)")
            try await services.tasks.save(task)
            try await services.tasks.setDone(true, id: task.id, now: day(index))
        }

        var iterator = services.tasks.observeLists(doneLimit: 3).makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.done.map(\.title) == ["Tâche 4", "Tâche 3", "Tâche 2"])
    }
}

@Suite("Calendrier des tâches")
struct TaskCalendarTests {
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .now
    }

    @Test("Novembre 2026, semaine du lundi : six semaines entières, du 26 octobre au 6 décembre")
    func mondayGrid() {
        let calendar = calendar(firstWeekday: 2)
        let days = TaskCalendar.gridDays(containing: date(2026, 11, 14, hour: 17, calendar: calendar), calendar: calendar)

        #expect(days.count == 42)
        #expect(days.first == date(2026, 10, 26, calendar: calendar))
        #expect(days.last == date(2026, 12, 6, calendar: calendar))
        #expect(days.allSatisfy { $0 == calendar.startOfDay(for: $0) })
    }

    @Test("Semaine du dimanche : novembre 2026 tient en cinq semaines")
    func sundayGrid() {
        let calendar = calendar(firstWeekday: 1)
        let days = TaskCalendar.gridDays(containing: date(2026, 11, 3, calendar: calendar), calendar: calendar)

        #expect(days.count == 35)
        #expect(days.first == date(2026, 11, 1, calendar: calendar))
        #expect(days.last == date(2026, 12, 5, calendar: calendar))
    }

    @Test("Février 2027 commence un lundi et finit un dimanche : quatre semaines, rien d'autre")
    func fourWeeks() {
        let calendar = calendar(firstWeekday: 2)
        let days = TaskCalendar.gridDays(containing: date(2027, 2, 10, calendar: calendar), calendar: calendar)

        #expect(days.count == 28)
        #expect(days.first == date(2027, 2, 1, calendar: calendar))
        #expect(days.last == date(2027, 2, 28, calendar: calendar))
    }

    @Test("Le passage à l'heure d'hiver ne décale aucun jour")
    func daylightSavingChange() {
        let calendar = calendar(firstWeekday: 2)
        let days = TaskCalendar.gridDays(containing: date(2026, 10, 15, calendar: calendar), calendar: calendar)

        #expect(days.count == 35)
        #expect(days.allSatisfy { $0 == calendar.startOfDay(for: $0) })
        #expect(Set(days).count == days.count)
    }

    @Test("Les tâches se rangent par jour d'échéance, les ouvertes avant les terminées, les sans date à part")
    func groupsByDay() {
        let calendar = calendar(firstWeekday: 2)
        let morning = date(2026, 11, 5, hour: 8, calendar: calendar)
        let evening = date(2026, 11, 5, hour: 21, calendar: calendar)
        var done = TaskItem(title: "Faite", dueAt: morning, priority: .high)
        done.status = .done
        let open = TaskItem(title: "À faire", dueAt: evening)
        let later = TaskItem(title: "Plus tard", dueAt: date(2026, 11, 9, calendar: calendar))
        let undated = TaskItem(title: "Sans date")

        let grouped = TaskCalendar.tasksByDay([done, later, undated, open], calendar: calendar)

        #expect(grouped.count == 2)
        #expect(grouped[date(2026, 11, 5, calendar: calendar)]?.map(\.title) == ["À faire", "Faite"])
        #expect(grouped[date(2026, 11, 9, calendar: calendar)]?.map(\.title) == ["Plus tard"])
    }

    @Test("La base donne les tâches de la plage, terminées comprises, sans la corbeille ni les autres jours")
    func observesScheduledRange() async throws {
        let calendar = calendar(firstWeekday: 2)
        let services = try AppServices.inMemory()
        let start = date(2026, 11, 1, calendar: calendar)
        let end = date(2026, 12, 1, calendar: calendar)
        let inside = TaskItem(title: "Dedans", dueAt: date(2026, 11, 12, calendar: calendar))
        let first = TaskItem(title: "Premier jour", dueAt: start)
        let finished = TaskItem(title: "Finie", dueAt: date(2026, 11, 20, calendar: calendar))
        let atEnd = TaskItem(title: "Au bord", dueAt: end)
        let before = TaskItem(title: "Avant", dueAt: date(2026, 10, 31, hour: 23, calendar: calendar))
        let trashed = TaskItem(title: "Supprimée", dueAt: date(2026, 11, 13, calendar: calendar))
        let undated = TaskItem(title: "Sans date")
        for task in [inside, first, finished, atEnd, before, trashed, undated] { try await services.tasks.save(task) }
        try await services.tasks.setDone(true, id: finished.id)
        try await services.tasks.trash(id: trashed.id)

        var iterator = services.tasks.observeScheduled(from: start, to: end).makeAsyncIterator()
        let tasks = try #require(try await iterator.next())

        #expect(Set(tasks.map(\.title)) == ["Dedans", "Premier jour", "Finie"])
    }
}
