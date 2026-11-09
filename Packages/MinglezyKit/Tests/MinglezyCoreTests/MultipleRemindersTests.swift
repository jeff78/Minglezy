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

/// Dimanche 8 novembre 2026, midi.
private let now = date(2026, 11, 8, hour: 12)

private func inHours(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3_600) }

/// Plusieurs rappels par tâche (décision D128) : les dates, les notifications, les 64 d'iOS, la récurrence et l'enregistrement.
@Suite("Plusieurs rappels par tâche")
struct MultipleRemindersTests {
    @Test("Le gratuit offre un rappel, Plus jusqu'à cinq")
    func limits() {
        #expect(TaskItem.freeReminders == 1)
        #expect(TaskItem.maximumReminders == 5)
    }

    @Test("Les rappels sont le premier puis les autres, et on ne peut pas dépasser cinq")
    func remindersAndCap() {
        var task = TaskItem(title: "Rendez-vous")
        #expect(task.reminders.isEmpty)
        #expect(task.canAddReminder)

        task.reminderAt = inHours(1)
        task.extraReminders = [inHours(2), inHours(3)]
        #expect(task.reminders == [inHours(1), inHours(2), inHours(3)])
        #expect(task.canAddReminder)

        task.extraReminders = [inHours(2), inHours(3), inHours(4), inHours(5)]
        #expect(task.reminders.count == 5)
        #expect(!task.canAddReminder)
    }

    @Test("Les notifications sont les rappels à venir, de la plus proche à la plus lointaine, sans doublon")
    func fireDates() {
        var task = TaskItem(title: "Rendez-vous", reminderAt: inHours(3))
        task.extraReminders = [inHours(-1), inHours(1), inHours(1), inHours(2)]
        #expect(ReminderPlan.fireDates(for: task, now: now) == [inHours(1), inHours(2), inHours(3)])
    }

    @Test("Une tâche terminée ou supprimée ne sonne plus du tout")
    func nothingForFinishedTasks() {
        var task = TaskItem(title: "Fait", reminderAt: inHours(1))
        task.extraReminders = [inHours(2)]
        task.status = .done
        #expect(ReminderPlan.fireDates(for: task, now: now).isEmpty)

        task.status = .todo
        task.deletedAt = now
        #expect(ReminderPlan.fireDates(for: task, now: now).isEmpty)
    }

    @Test("Le premier rappel garde l'identifiant de la tâche, les autres ont le leur")
    func identifiers() {
        let id = UUID()
        #expect(ReminderPlan.identifier(taskId: id, index: 0) == id.uuidString)
        #expect(ReminderPlan.identifier(taskId: id, index: 2) == "\(id.uuidString)#2")
        let all = ReminderPlan.identifiers(taskId: id)
        #expect(all.count == TaskItem.maximumReminders)
        #expect(Set(all).count == all.count)
    }

    @Test("Au-delà de 64 notifications, les plus proches sont gardées")
    func systemLimit() {
        var tasks: [TaskItem] = []
        for index in 0..<40 {
            var task = TaskItem(title: "Tâche \(index)", reminderAt: inHours(Double(index) + 1))
            task.extraReminders = [inHours(Double(index) + 100)]
            tasks.append(task)
        }
        let kept = ReminderPlan.entries(for: tasks, now: now)
        #expect(kept.count == ReminderPlan.systemLimit)
        #expect(kept.map(\.date) == kept.map(\.date).sorted())
        // Les 40 premiers rappels (heures 1 à 40) sont tous là, puis les 24 plus proches des seconds.
        #expect(kept.prefix(40).allSatisfy { $0.index == 0 })
        #expect(kept.last?.date == inHours(100 + 23))
    }

    @Test("Moins de 64 notifications : toutes sont gardées")
    func underTheLimit() {
        var task = TaskItem(title: "Une", reminderAt: inHours(1))
        task.extraReminders = [inHours(2)]
        #expect(ReminderPlan.entries(for: [task], now: now).count == 2)
    }

    @Test("Les rappels en plus sont enregistrés et relus, à la seconde près")
    func persistence() async throws {
        let services = try AppServices.inMemory()
        var task = TaskItem(title: "Dentiste", dueAt: date(2026, 11, 9), reminderAt: date(2026, 11, 9, hour: 8))
        task.extraReminders = [date(2026, 11, 8, hour: 18), date(2026, 11, 9, hour: 7, minute: 30)]
        try await services.tasks.save(task)

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.extraReminders == task.extraReminders)
        #expect(stored.reminders.count == 3)
    }

    @Test("Une tâche sans rappel en plus en garde une liste vide")
    func emptyByDefault() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Simple")
        try await services.tasks.save(task)
        #expect(try await services.tasks.task(id: task.id)?.extraReminders == [])
    }

    @Test("Enregistrer une tâche reprogramme tous ses rappels")
    func savingSyncsTheScheduler() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        var task = TaskItem(title: "Appeler", reminderAt: inHours(1))
        task.extraReminders = [inHours(2)]
        try await services.tasks.save(task)
        #expect(spy.calls.last?.extraReminders == [inHours(2)])
    }

    @Test("Terminer une tâche récurrente fait avancer tous ses rappels du même nombre de périodes")
    func recurrenceMovesEveryReminder() {
        var task = TaskItem(
            title: "Médicament",
            dueAt: date(2026, 11, 5),
            reminderAt: date(2026, 11, 5, hour: 8),
            recurrence: .daily
        )
        task.extraReminders = [date(2026, 11, 4, hour: 20), date(2026, 11, 5, hour: 7)]
        let next = task.rolledForward(now: date(2026, 11, 5, hour: 9), calendar: calendar)
        #expect(next?.dueAt == date(2026, 11, 6))
        #expect(next?.reminderAt == date(2026, 11, 6, hour: 8))
        #expect(next?.extraReminders == [date(2026, 11, 5, hour: 20), date(2026, 11, 6, hour: 7)])
    }

    @Test("Les prochaines fois d'une tâche récurrente montrent aussi les rappels en plus")
    func projectedOccurrencesMoveExtraReminders() {
        var task = TaskItem(
            title: "Arroser",
            dueAt: date(2026, 11, 9),
            reminderAt: date(2026, 11, 9, hour: 8),
            recurrence: .weekly
        )
        task.extraReminders = [date(2026, 11, 9, hour: 7)]
        let projected = TaskCalendar.projectedOccurrences(
            of: [task], from: date(2026, 11, 15), to: date(2026, 11, 22), now: now, calendar: calendar)
        #expect(projected[date(2026, 11, 16)]?.first?.extraReminders == [date(2026, 11, 16, hour: 7)])
    }

    @Test("Déposer une tâche sur un autre jour déplace tous ses rappels, à la même heure")
    func reschedulingMovesEveryReminder() async throws {
        let services = try AppServices.inMemory()
        var task = TaskItem(title: "RDV", dueAt: date(2026, 11, 9), reminderAt: date(2026, 11, 9, hour: 9))
        task.extraReminders = [date(2026, 11, 8, hour: 18)]
        try await services.tasks.save(task)

        try await services.tasks.reschedule(id: task.id, to: date(2026, 11, 12), now: now, calendar: calendar)

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.reminderAt == date(2026, 11, 12, hour: 9))
        #expect(stored.extraReminders == [date(2026, 11, 11, hour: 18)])
    }

    @Test("Un rappel en plus ajouté ailleurs n'est pas défait par un enregistrement de l'écran")
    func extraRemindersFollowTheRemoteChange() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Appeler", reminderAt: inHours(1))
        try await services.tasks.save(task)
        let known = try #require(try await services.tasks.task(id: task.id))

        var remote = known
        remote.extraReminders = [inHours(5)]
        remote.updatedAt = known.updatedAt.addingTimeInterval(60)
        try await services.tasks.save(remote)

        var edited = known
        edited.title = "Appeler Marie"
        let saved = try await services.tasks.saveEdited(edited, basedOn: known)
        #expect(saved.title == "Appeler Marie")
        #expect(saved.extraReminders == [inHours(5)])
    }

    @Test("Au lancement, seules les tâches ouvertes avec un rappel sont reprogrammées")
    func refreshingAtLaunch() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let open = TaskItem(title: "Ouverte", reminderAt: inHours(1))
        var done = TaskItem(title: "Faite", reminderAt: inHours(2))
        done.status = .done
        let without = TaskItem(title: "Sans rappel")
        for task in [open, done, without] { try await services.tasks.save(task) }

        await services.tasks.refreshReminders()

        #expect(spy.refreshes.last?.map(\.title) == ["Ouverte"])
    }

    @Test("Les rappels en plus se lisent et s'écrivent pour la synchronisation, et un texte illisible donne une liste vide")
    func syncText() {
        #expect([Date]().syncText == nil)
        let dates = [moment(5), moment(3_600)]
        #expect([Date](syncText: dates.syncText) == dates)
        #expect([Date](syncText: "pas du JSON") == [])
        #expect([Date](syncText: nil) == [])
    }

    @Test("L'export liste les rappels en plus")
    func export() {
        var task = TaskItem(title: "Rendez-vous", dueAt: date(2026, 11, 9), reminderAt: date(2026, 11, 9, hour: 8))
        task.extraReminders = [date(2026, 11, 8, hour: 18)]
        let markdown = TaskExport.markdown([task]) { _ in nil }
        #expect(markdown.contains("rappels en plus"))
        let csv = TaskExport.csv([task], spaceName: { _ in nil }, noteTitle: { _ in nil })
        #expect(csv.contains(ExportDates.moment(date(2026, 11, 8, hour: 18))))
    }
}

private func moment(_ seconds: Double) -> Date {
    Date(timeIntervalSince1970: 1_800_000_000 + seconds)
}
