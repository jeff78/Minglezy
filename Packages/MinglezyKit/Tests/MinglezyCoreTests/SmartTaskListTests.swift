import Foundation
import GRDB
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

/// Dimanche 8 novembre 2026, midi.
private let now = date(2026, 11, 8, hour: 12)
private let today = date(2026, 11, 8)

/// Les critères d'une liste intelligente de tâches (décision D128).
@Suite("Critères des listes intelligentes de tâches")
struct SmartTaskFilterTests {
    private func matches(_ filter: TaskFilter, _ task: TaskItem, tree: SpaceTree = SpaceTree()) -> Bool {
        filter.matches(task, tree: tree, now: now, calendar: calendar)
    }

    @Test("Un filtre vide garde les tâches ouvertes et ni les terminées ni les supprimées")
    func emptyFilter() {
        let filter = TaskFilter()
        #expect(filter.isEmpty)
        #expect(filter.activeCount == 0)
        #expect(matches(filter, TaskItem(title: "Ouverte")))
        var done = TaskItem(title: "Faite")
        done.status = .done
        #expect(!matches(filter, done))
        var trashed = TaskItem(title: "Supprimée")
        trashed.deletedAt = now
        #expect(!matches(filter, trashed))
    }

    @Test("L'état choisit les terminées ou toutes les tâches")
    func state() {
        var done = TaskItem(title: "Faite")
        done.status = .done
        let open = TaskItem(title: "Ouverte")
        var filter = TaskFilter()
        filter.state = .done
        #expect(matches(filter, done))
        #expect(!matches(filter, open))
        filter.state = .all
        #expect(matches(filter, done))
        #expect(matches(filter, open))
        #expect(filter.activeCount == 1)
    }

    @Test("Les priorités se cumulent en « ou », et « aucune » se choisit comme les autres")
    func priorities() {
        var filter = TaskFilter()
        filter.priorities = [.high, .unset]
        #expect(matches(filter, TaskItem(title: "A", priority: .high)))
        #expect(matches(filter, TaskItem(title: "B", priority: .unset)))
        #expect(!matches(filter, TaskItem(title: "C", priority: .low)))
        #expect(!matches(filter, TaskItem(title: "D", priority: .medium)))
    }

    @Test("L'échéance : en retard, aujourd'hui, cette semaine, sans date")
    func due() {
        let overdue = TaskItem(title: "Retard", dueAt: date(2026, 11, 6))
        let todayTask = TaskItem(title: "Aujourd'hui", dueAt: today)
        let inThreeDays = TaskItem(title: "Bientôt", dueAt: date(2026, 11, 11))
        let nextMonth = TaskItem(title: "Loin", dueAt: date(2026, 12, 20))
        let undated = TaskItem(title: "Sans date")
        let everything = [overdue, todayTask, inThreeDays, nextMonth, undated]

        func titles(_ due: TaskFilter.Due) -> [String] {
            var filter = TaskFilter()
            filter.due = due
            return everything.filter { matches(filter, $0) }.map(\.title)
        }
        #expect(titles(.overdue) == ["Retard"])
        #expect(titles(.today) == ["Aujourd'hui"])
        #expect(titles(.week) == ["Aujourd'hui", "Bientôt"])
        #expect(titles(.none) == ["Sans date"])
    }

    @Test("Le dossier comprend ses sous-dossiers, et un dossier supprimé ne garde rien")
    func folder() {
        let parent = Space(name: "Travail")
        let child = Space(name: "Projet", parentId: parent.id)
        let other = Space(name: "Maison")
        let tree = SpaceTree(spaces: [parent, child, other])
        var filter = TaskFilter()
        filter.spaceId = parent.id

        #expect(matches(filter, TaskItem(title: "Dans le dossier", spaceId: parent.id), tree: tree))
        #expect(matches(filter, TaskItem(title: "Dans le sous-dossier", spaceId: child.id), tree: tree))
        #expect(!matches(filter, TaskItem(title: "Ailleurs", spaceId: other.id), tree: tree))
        #expect(!matches(filter, TaskItem(title: "Sans dossier"), tree: tree))

        filter.spaceId = UUID()
        #expect(!matches(filter, TaskItem(title: "Dans le dossier", spaceId: parent.id), tree: tree))
    }

    @Test("Rappel, heure et répétition")
    func flags() {
        var extraOnly = TaskItem(title: "Rappel en plus")
        extraOnly.extraReminders = [now.addingTimeInterval(3_600)]
        let reminder = TaskItem(title: "Rappel", reminderAt: now.addingTimeInterval(3_600))
        let timed = TaskItem(title: "Heure", dueAt: today, startMinute: 600)
        let recurring = TaskItem(title: "Répétée", dueAt: today, recurrence: .weekly)
        let plain = TaskItem(title: "Simple")

        func titles(_ configure: (inout TaskFilter) -> Void) -> [String] {
            var filter = TaskFilter()
            configure(&filter)
            return [extraOnly, reminder, timed, recurring, plain].filter { matches(filter, $0) }.map(\.title)
        }
        #expect(titles { $0.hasReminder = true } == ["Rappel en plus", "Rappel"])
        #expect(titles { $0.hasTimeBlock = true } == ["Heure"])
        #expect(titles { $0.recurringOnly = true } == ["Répétée"])
    }

    @Test("Les critères se cumulent")
    func combined() {
        var filter = TaskFilter()
        filter.priorities = [.high]
        filter.due = .today
        #expect(filter.activeCount == 2)
        #expect(matches(filter, TaskItem(title: "Oui", dueAt: today, priority: .high)))
        #expect(!matches(filter, TaskItem(title: "Mauvaise priorité", dueAt: today, priority: .low)))
        #expect(!matches(filter, TaskItem(title: "Mauvais jour", dueAt: date(2026, 11, 9), priority: .high)))
    }

    @Test("Les ouvertes viennent d'abord, dans l'ordre d'une liste de tâches, puis les terminées, la plus récente d'abord")
    func applyOrdering() {
        var filter = TaskFilter()
        filter.state = .all
        let late = TaskItem(title: "En retard", dueAt: date(2026, 11, 1))
        let soon = TaskItem(title: "Demain", dueAt: date(2026, 11, 9))
        var doneOld = TaskItem(title: "Faite hier")
        doneOld.status = .done
        doneOld.completedAt = date(2026, 11, 7)
        var doneNew = TaskItem(title: "Faite ce matin")
        doneNew.status = .done
        doneNew.completedAt = date(2026, 11, 8, hour: 9)

        let result = filter.apply(to: [doneOld, soon, doneNew, late], tree: SpaceTree(), now: now, calendar: calendar)
        #expect(result.map(\.title) == ["En retard", "Demain", "Faite ce matin", "Faite hier"])
    }

    @Test("Les critères s'enregistrent en JSON et se relisent")
    func jsonRoundTrip() {
        var filter = TaskFilter()
        filter.state = .all
        filter.priorities = [.high, .low]
        filter.spaceId = UUID()
        filter.due = .week
        filter.hasReminder = true
        filter.hasTimeBlock = true
        filter.recurringOnly = true
        #expect(TaskFilter(json: filter.json) == filter)
        #expect(TaskFilter().json == "{}")
    }

    @Test("Un texte illisible ou venu d'une version plus récente ne filtre rien de plus")
    func tolerantReading() {
        #expect(TaskFilter(json: "pas du JSON") == TaskFilter())
        #expect(TaskFilter(json: #"{"due":"dans-un-an","state":"inconnu","priorities":[2,99]}"#).due == nil)
        #expect(TaskFilter(json: #"{"state":"inconnu"}"#).state == .open)
        #expect(TaskFilter(json: #"{"priorities":[2,99]}"#).priorities == [.medium])
        // « Signalées » n'existe plus (D144) : une liste qui l'avait garde ses autres critères.
        #expect(TaskFilter(json: #"{"favoriteOnly":true,"recurringOnly":true}"#).json == #"{"recurringOnly":true}"#)
    }
}

@Suite("Listes intelligentes de tâches enregistrées")
struct SmartTaskListRepositoryTests {
    @Test("Une liste s'enregistre, se relit, se renomme et se supprime sans toucher aucune tâche")
    func lifecycle() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Urgente", priority: .high)
        try await services.tasks.save(task)

        var filter = TaskFilter()
        filter.priorities = [.high]
        var list = SmartTaskList(name: "Urgences", filter: filter)
        try await services.smartTaskLists.save(list)

        let stored = try #require(try await services.smartTaskLists.smartTaskList(id: list.id))
        #expect(stored.name == "Urgences")
        #expect(stored.filter == filter)

        list.name = "Très urgent"
        try await services.smartTaskLists.save(list)
        #expect(try await services.smartTaskLists.smartTaskList(id: list.id)?.name == "Très urgent")

        try await services.smartTaskLists.delete(id: list.id)
        #expect(try await services.smartTaskLists.smartTaskList(id: list.id) == nil)
        #expect(try await services.tasks.task(id: task.id)?.deletedAt == nil, "La tâche n'est pas touchée")
    }

    @Test("Les listes sont rendues dans l'ordre choisi, puis par nom, sans les supprimées")
    func observation() async throws {
        let services = try AppServices.inMemory()
        try await services.smartTaskLists.save(SmartTaskList(name: "Zèbre", sortOrder: 0))
        try await services.smartTaskLists.save(SmartTaskList(name: "Abeille", sortOrder: 0))
        try await services.smartTaskLists.save(SmartTaskList(name: "Premier", sortOrder: -1))
        let removed = SmartTaskList(name: "Supprimée")
        try await services.smartTaskLists.save(removed)
        try await services.smartTaskLists.delete(id: removed.id)

        var iterator = services.smartTaskLists.observeAll().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.map(\.name) == ["Premier", "Abeille", "Zèbre"])
    }

    @Test("Une liste supprimée depuis plus de 30 jours est effacée pour de bon")
    func purge() async throws {
        let services = try AppServices.inMemory()
        let list = SmartTaskList(name: "Ancienne")
        try await services.smartTaskLists.save(list)
        try await services.smartTaskLists.delete(id: list.id, now: now)

        let erased = try await services.trash.purgeExpired(now: now.addingTimeInterval(31 * 86_400))
        #expect(erased >= 1)
        let remaining = try await services.database.reader.read { db in try SmartTaskList.fetchCount(db) }
        #expect(remaining == 0)
    }
}
