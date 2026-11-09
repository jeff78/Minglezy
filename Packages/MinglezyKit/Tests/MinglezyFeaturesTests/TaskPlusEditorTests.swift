import Foundation
import Testing

@testable import MinglezyCore
@testable import MinglezyFeatures

/// L'écran d'une tâche avec plusieurs rappels et un bloc de temps (décision D128).
@MainActor
@Suite("Écran d'une tâche : rappels et bloc de temps")
struct TaskPlusEditorTests {
    private func model(_ task: TaskItem, services: AppServices? = nil) throws -> (TaskEditorModel, AppServices) {
        let services = try services ?? AppServices.inMemory()
        return (TaskEditorModel(task: task, services: services, isNew: false), services)
    }

    /// Une horloge figée à la seconde : chaque appel rend la même date pour le même nombre d'heures.
    private static let base = Date(timeIntervalSince1970: (Date.now.timeIntervalSince1970 / 60).rounded(.down) * 60)

    private func inHours(_ hours: Double) -> Date { Self.base.addingTimeInterval(hours * 3_600) }

    // MARK: - Plusieurs rappels

    @Test("Sans rappel on ne peut pas en ajouter un autre, avec un premier rappel on le peut")
    func addingNeedsAFirstReminder() throws {
        let (empty, _) = try model(TaskItem(title: "A"))
        #expect(empty.reminderCount == 0)
        #expect(!empty.canAddReminder)
        empty.addReminder()
        #expect(empty.extraReminders.isEmpty)

        let (withFirst, _) = try model(TaskItem(title: "B", reminderAt: inHours(1)))
        #expect(withFirst.reminderCount == 1)
        #expect(withFirst.canAddReminder)
    }

    @Test("Le gratuit s'arrête au premier rappel : en ajouter un autre demande Plus")
    func nextReminderNeedsPlus() throws {
        let (none, _) = try model(TaskItem(title: "A"))
        #expect(!none.addingReminderNeedsPlus, "Le premier rappel est libre")
        let (one, _) = try model(TaskItem(title: "B", reminderAt: inHours(1)))
        #expect(one.addingReminderNeedsPlus)
    }

    @Test("Un rappel ajouté tombe une heure après le dernier, et il y en a cinq au plus")
    func addingAndTheCap() throws {
        let first = inHours(2)
        let (model, _) = try model(TaskItem(title: "RDV", reminderAt: first))
        model.addReminder()
        #expect(model.extraReminders == [first.addingTimeInterval(3_600)])
        model.addReminder()
        model.addReminder()
        model.addReminder()
        #expect(model.reminderCount == TaskItem.maximumReminders)
        #expect(!model.canAddReminder)
        model.addReminder()
        #expect(model.extraReminders.count == 4, "Un cinquième rappel en plus est refusé")
    }

    @Test("Un rappel en plus se modifie et se retire")
    func editingAndRemoving() throws {
        var task = TaskItem(title: "RDV", reminderAt: inHours(1))
        task.extraReminders = [inHours(2), inHours(3)]
        let (model, _) = try model(task)
        model.setExtraReminder(at: 0, to: inHours(9))
        #expect(model.extraReminders.first == inHours(9))
        model.removeExtraReminder(at: 1)
        #expect(model.extraReminders.count == 1)
        model.removeExtraReminder(at: 5)
        #expect(model.extraReminders.count == 1, "Un rang qui n'existe pas est ignoré")
    }

    @Test("Couper le rappel coupe tous les rappels")
    func turningOffRemovesEverything() async throws {
        var task = TaskItem(title: "RDV", reminderAt: inHours(1))
        task.extraReminders = [inHours(2)]
        let (model, _) = try model(task)
        await model.setReminderEnabled(false)
        #expect(model.reminderDate == nil)
        #expect(model.extraReminders.isEmpty)
    }

    @Test("Des rappels en plus sans premier rappel : le premier de la liste prend la tête")
    func orphanExtraRemindersAreAdopted() throws {
        var task = TaskItem(title: "RDV")
        task.extraReminders = [inHours(2), inHours(3)]
        let (model, _) = try model(task)
        #expect(model.reminderDate == inHours(2))
        #expect(model.extraReminders == [inHours(3)])
    }

    @Test("Les rappels sont enregistrés avec la tâche")
    func remindersAreSaved() async throws {
        var task = TaskItem(title: "RDV", reminderAt: inHours(1))
        task.extraReminders = [inHours(2)]
        let services = try AppServices.inMemory()
        try await services.tasks.save(task)
        let known = try #require(try await services.tasks.task(id: task.id))
        let model = TaskEditorModel(task: known, services: services, isNew: false)

        model.addReminder()
        await model.flush()

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.extraReminders.count == 2)
    }

    // MARK: - Bloc de temps

    @Test("Donner une heure demande une échéance, avec 9 h et une heure par défaut")
    func enablingTheTimeBlock() throws {
        let (model, _) = try model(TaskItem(title: "A"))
        model.setTimeBlockEnabled(true)
        #expect(model.startMinute == nil, "Sans échéance, rien ne se passe")

        model.dueDate = Calendar.current.startOfDay(for: inHours(72))
        model.setTimeBlockEnabled(true)
        #expect(model.startMinute == TaskItem.defaultStartMinute)
        #expect(model.durationMinutes == TaskItem.defaultDurationMinutes)
        model.setTimeBlockEnabled(false)
        #expect(model.startMinute == nil)
        #expect(model.durationMinutes == nil)
    }

    @Test("Retirer l'échéance retire l'heure et la durée")
    func removingTheDueDateRemovesTheTime() throws {
        let due = Calendar.current.startOfDay(for: inHours(72))
        let (model, _) = try model(TaskItem(title: "A", dueAt: due, startMinute: 600, durationMinutes: 30))
        model.dueDate = nil
        #expect(model.startMinute == nil)
        #expect(model.durationMinutes == nil)
    }

    @Test("L'heure choisie dans le sélecteur devient des minutes depuis minuit")
    func settingTheStartTime() throws {
        let calendar = Calendar.current
        let due = calendar.startOfDay(for: inHours(72))
        let (model, _) = try model(TaskItem(title: "A", dueAt: due, startMinute: 540))
        let picked = calendar.date(bySettingHour: 16, minute: 45, second: 0, of: due) ?? due
        model.setStartTime(picked)
        #expect(model.startMinute == 16 * 60 + 45)
        #expect(model.startDate() == picked)
    }

    @Test("L'heure et la durée sont enregistrées avec la tâche")
    func timeBlockIsSaved() async throws {
        let services = try AppServices.inMemory()
        let due = Calendar.current.startOfDay(for: inHours(72))
        let task = TaskItem(title: "RDV", dueAt: due)
        try await services.tasks.save(task)
        let known = try #require(try await services.tasks.task(id: task.id))
        let model = TaskEditorModel(task: known, services: services, isNew: false)

        model.setTimeBlockEnabled(true)
        model.durationMinutes = 90
        await model.flush()

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.startMinute == 540)
        #expect(stored.durationMinutes == 90)
    }

    @Test("Un rappel « avant » devient le premier rappel s'il n'y en a pas, sinon un rappel de plus")
    func reminderBeforeTheStart() async throws {
        let due = Calendar.current.startOfDay(for: inHours(96))
        let (model, _) = try model(TaskItem(title: "RDV", dueAt: due, startMinute: 14 * 60, durationMinutes: 60))
        let start = try #require(model.startDate())

        await model.addReminder(before: .oneHour)
        #expect(model.reminderDate == start.addingTimeInterval(-3_600))
        #expect(model.extraReminders.isEmpty)

        await model.addReminder(before: .tenMinutes)
        #expect(model.extraReminders == [start.addingTimeInterval(-600)])
    }

    @Test("Un rappel « avant » déjà passé n'est pas posé")
    func pastReminderIsRefused() async throws {
        let due = Calendar.current.startOfDay(for: .now)
        let (model, _) = try model(TaskItem(title: "RDV", dueAt: due, startMinute: 0, durationMinutes: 30))
        #expect(model.reminderDate(before: .oneDay) == nil)
        await model.addReminder(before: .oneDay)
        #expect(model.reminderDate == nil)
    }

    @Test("Les rappels « avant » respectent le plafond de cinq")
    func beforeRemindersAreCapped() async throws {
        let due = Calendar.current.startOfDay(for: inHours(96))
        var task = TaskItem(title: "RDV", dueAt: due, startMinute: 14 * 60, durationMinutes: 60)
        task.reminderAt = inHours(1)
        task.extraReminders = [inHours(2), inHours(3), inHours(4), inHours(5)]
        let (model, _) = try model(task)
        await model.addReminder(before: .oneHour)
        #expect(model.extraReminders.count == 4)
    }
}
