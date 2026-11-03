import Foundation
import Testing

@testable import MinglezyCore

/// Faux planificateur : garde la trace des tâches synchronisées.
private final class SpyScheduler: ReminderScheduling, @unchecked Sendable {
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
