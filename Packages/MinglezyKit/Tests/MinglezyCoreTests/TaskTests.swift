import Foundation
import GRDB
import Testing

@testable import MinglezyCore

/// Faux planificateur : garde la trace des tâches synchronisées.
final class SpyScheduler: ReminderScheduling, @unchecked Sendable {
    private let lock = NSLock()
    private var synced: [TaskItem] = []
    private var refreshed: [[TaskItem]] = []
    var permission = true

    /// Les listes reçues à chaque reprogrammation d'ensemble (D128).
    var refreshes: [[TaskItem]] {
        lock.withLock { refreshed }
    }

    var calls: [TaskItem] {
        lock.withLock { synced }
    }

    func requestPermission() async -> Bool { permission }
    func isPermissionDenied() async -> Bool { !permission }
    func sync(_ task: TaskItem) async {
        lock.withLock { synced.append(task) }
    }
    func refreshAll(_ tasks: [TaskItem]) async {
        lock.withLock { refreshed.append(tasks) }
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

    @Test("Toutes les terminées restent consultables, la plus récente d'abord")
    func doneListKeepsEveryTask() async throws {
        let services = try AppServices.inMemory()
        let total = 45
        for index in 0..<total {
            let task = TaskItem(title: "Tâche \(index)")
            try await services.tasks.save(task)
            try await services.tasks.setDone(true, id: task.id, now: now.addingTimeInterval(Double(index) * 60))
        }

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.done.count == total, "Aucune tâche terminée n'est cachée")
        #expect(lists.done.first?.title == "Tâche 44")
        #expect(lists.done.last?.title == "Tâche 0")
    }

    @Test("Rouvrir une tâche terminée la remet parmi les ouvertes, et la sort des terminées")
    func reopenedTaskLeavesTheDoneList() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Reprise", dueAt: day(2))
        try await services.tasks.save(task)
        try await services.tasks.setDone(true, id: task.id, now: now)
        try await services.tasks.setDone(false, id: task.id, now: now)

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.open.map(\.id) == [task.id])
        #expect(lists.done.isEmpty)
        #expect(lists.open.first?.dueAt == day(2), "Elle garde son échéance, donc retrouve sa place par date")
    }
}

@Suite("Ordre des tâches choisi à la main")
struct TaskManualOrderTests {
    /// Trois tâches du même jour, enregistrées dans l'ordre A, B, C.
    private func threeTasks() async throws -> (AppServices, [TaskItem]) {
        let services = try AppServices.inMemory()
        var tasks: [TaskItem] = []
        for (index, title) in ["A", "B", "C"].enumerated() {
            let task = TaskItem(title: title, dueAt: day(0), now: now.addingTimeInterval(Double(index)))
            try await services.tasks.save(task)
            tasks.append(task)
        }
        return (services, tasks)
    }

    private func openTitles(_ services: AppServices) async throws -> [String] {
        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        return TaskGrouping.sections(for: lists.open, now: now, calendar: calendar).flatMap(\.tasks).map(\.title)
    }

    @Test("Sans déplacement, l'ordre reste celui des priorités et des dates")
    func automaticOrderIsUnchanged() async throws {
        let services = try AppServices.inMemory()
        let low = TaskItem(title: "Basse", dueAt: day(0), priority: .low, now: now)
        let high = TaskItem(title: "Haute", dueAt: day(0), priority: .high, now: now)
        try await services.tasks.save(low)
        try await services.tasks.save(high)
        #expect(try await openTitles(services) == ["Haute", "Basse"])
        #expect(try await services.tasks.task(id: high.id)?.sortOrder == nil)
    }

    @Test("Glisser une tâche la place où on l'a lâchée, et cela dure")
    func moveSticks() async throws {
        let (services, tasks) = try await threeTasks()
        // C passe en tête : l'affichage est C, A, B.
        try await services.tasks.reorder(orderedIds: [tasks[2].id, tasks[0].id, tasks[1].id], moved: tasks[2].id)
        #expect(try await openTitles(services) == ["C", "A", "B"])
        // A passe en dernier : C, B, A.
        try await services.tasks.reorder(orderedIds: [tasks[2].id, tasks[1].id, tasks[0].id], moved: tasks[0].id)
        #expect(try await openTitles(services) == ["C", "B", "A"])
    }

    @Test("Après le premier déplacement, un déplacement n'écrit qu'une seule tâche")
    func laterMovesTouchOneTask() async throws {
        let (services, tasks) = try await threeTasks()
        try await services.tasks.reorder(orderedIds: [tasks[2].id, tasks[0].id, tasks[1].id], moved: tasks[2].id)
        var before: [UUID: TaskItem] = [:]
        for task in tasks { before[task.id] = try await services.tasks.task(id: task.id) }
        let later = now.addingTimeInterval(3_600)

        try await services.tasks.reorder(orderedIds: [tasks[2].id, tasks[1].id, tasks[0].id], moved: tasks[1].id, now: later)

        let moved = try #require(try await services.tasks.task(id: tasks[1].id))
        #expect(moved.updatedAt.databaseMilliseconds == later.databaseMilliseconds)
        for other in [tasks[0], tasks[2]] {
            let after = try #require(try await services.tasks.task(id: other.id))
            #expect(after.updatedAt == before[other.id]?.updatedAt, "Les autres tâches ne sont pas réécrites")
            #expect(after.sortOrder == before[other.id]?.sortOrder)
        }
    }

    @Test("Une tâche neuve passe après celles qu'on a placées")
    func newTaskGoesLast() async throws {
        let (services, tasks) = try await threeTasks()
        try await services.tasks.reorder(orderedIds: [tasks[2].id, tasks[1].id, tasks[0].id], moved: tasks[2].id)
        try await services.tasks.save(TaskItem(title: "Neuve", dueAt: day(0), priority: .high, now: now))
        #expect(try await openTitles(services) == ["C", "B", "A", "Neuve"], "Même en priorité haute")
    }

    @Test("Un espace trop petit entre deux places renumérote le groupe sans changer l'ordre")
    func tinyGapRenumbers() async throws {
        let (services, tasks) = try await threeTasks()
        for (position, task) in tasks.enumerated() {
            try await services.database.writer.write { db in
                _ = try TaskItem.filter(key: task.id).updateAll(db, Column("sortOrder").set(to: Double(position) * 1e-12))
            }
        }
        // C se glisse entre A et B, dont les places sont presque confondues.
        try await services.tasks.reorder(orderedIds: [tasks[0].id, tasks[2].id, tasks[1].id], moved: tasks[2].id)
        #expect(try await openTitles(services) == ["A", "C", "B"])
        let orders = try await tasks.asyncMap { try await services.tasks.task(id: $0.id)?.sortOrder }
        #expect(orders == [0, 2, 1])
    }

    @Test("Dans un dossier, les tâches placées à la main passent avant les autres, qui gardent l'ordre des groupes")
    func folderOrder() {
        var placed = TaskItem(title: "Placée", dueAt: day(5), now: now)
        placed.sortOrder = 3
        var placedFirst = TaskItem(title: "Placée d'abord", now: now)
        placedFirst.sortOrder = 1
        let late = TaskItem(title: "En retard", dueAt: day(-1), now: now)
        let today = TaskItem(title: "Aujourd'hui", dueAt: day(0), now: now)

        let ordered = TaskGrouping.folderOrder(for: [today, placed, late, placedFirst], now: now, calendar: calendar)

        #expect(ordered.map(\.title) == ["Placée d'abord", "Placée", "En retard", "Aujourd'hui"])
    }

    @Test("Une tâche modifiée dans son écran garde la place qu'on lui a donnée")
    func editingKeepsThePlace() async throws {
        let (services, tasks) = try await threeTasks()
        try await services.tasks.reorder(orderedIds: [tasks[2].id, tasks[0].id, tasks[1].id], moved: tasks[2].id)
        var edited = try #require(try await services.tasks.task(id: tasks[2].id))
        let known = edited
        edited.title = "C modifiée"
        _ = try await services.tasks.saveEdited(edited, basedOn: known)
        #expect(try await openTitles(services) == ["C modifiée", "A", "B"])
    }
}

extension Sequence {
    fileprivate func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        for element in self { result.append(try await transform(element)) }
        return result
    }
}

@Suite("Déposer une tâche sur un jour du calendrier")
struct TaskRescheduleTests {
    @Test("L'échéance devient le jour choisi, et le rappel suit à la même heure")
    func movesDueDateAndReminder() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let task = TaskItem(title: "RDV", dueAt: day(1), reminderAt: day(1, hour: 9), priority: .high, now: now)
        try await services.tasks.save(task)

        try await services.tasks.reschedule(id: task.id, to: day(5, hour: 14), now: now, calendar: calendar)

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.dueAt == day(5), "Le début du jour, sans l'heure du dépôt")
        #expect(stored.reminderAt == day(5, hour: 9), "Quatre jours plus tard, à la même heure")
        #expect(stored.priority == .high)
        #expect(spy.calls.last?.reminderAt == day(5, hour: 9), "La notification est reprogrammée")
    }

    @Test("Une tâche déplacée perd sa place choisie à la main")
    func dropsTheManualPlace() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "A", dueAt: day(1), sortOrder: 3, now: now)
        try await services.tasks.save(task)
        try await services.tasks.reschedule(id: task.id, to: day(2), now: now, calendar: calendar)
        #expect(try await services.tasks.task(id: task.id)?.sortOrder == nil)
    }

    @Test("Déposer sur le jour où elle est déjà ne change rien, pas même la date de modification")
    func sameDayIsANoOp() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "A", dueAt: day(1), sortOrder: 3, now: now)
        try await services.tasks.save(task)
        try await services.tasks.reschedule(id: task.id, to: day(1, hour: 18), now: now.addingTimeInterval(60), calendar: calendar)
        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.sortOrder == 3)
        #expect(stored.updatedAt.databaseMilliseconds == now.databaseMilliseconds)
    }

    @Test("Une tâche terminée, à la corbeille ou introuvable n'est pas déplacée")
    func ignoresDoneAndTrashed() async throws {
        let services = try AppServices.inMemory()
        let done = TaskItem(title: "Finie", dueAt: day(1), now: now)
        let trashed = TaskItem(title: "Jetée", dueAt: day(1), now: now)
        try await services.tasks.save(done)
        try await services.tasks.save(trashed)
        try await services.tasks.setDone(true, id: done.id, now: now)
        try await services.tasks.trash(id: trashed.id, now: now)

        for id in [done.id, trashed.id, UUID()] {
            try await services.tasks.reschedule(id: id, to: day(4), now: now, calendar: calendar)
        }

        #expect(try await services.tasks.task(id: done.id)?.dueAt == day(1))
        #expect(try await services.tasks.task(id: trashed.id)?.dueAt == day(1))
    }

    @Test("Une tâche sans échéance prend le jour choisi, sans rappel inventé")
    func taskWithoutDueDate() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Sans date", now: now)
        try await services.tasks.save(task)
        try await services.tasks.reschedule(id: task.id, to: day(3), now: now, calendar: calendar)
        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.dueAt == day(3))
        #expect(stored.reminderAt == nil)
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
