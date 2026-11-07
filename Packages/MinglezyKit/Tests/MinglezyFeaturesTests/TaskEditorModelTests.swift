import Foundation
import Testing

@testable import MinglezyCore
@testable import MinglezyFeatures

/// L'enregistrement automatique de l'écran d'une tâche : rien n'est perdu, et ce qui a changé ailleurs n'est pas défait.
@MainActor
@Suite("Enregistrement automatique de l'écran d'une tâche")
struct TaskEditorModelTests {
    /// Une tâche enregistrée, ouverte dans son écran.
    private func open(_ task: TaskItem, in services: AppServices) async throws -> (TaskEditorModel, TaskItem) {
        try await services.tasks.save(task)
        let known = try #require(try await services.tasks.task(id: task.id))
        return (TaskEditorModel(task: known, services: services, isNew: false), known)
    }

    @Test("Une tâche terminée et une priorité changées ailleurs le restent, et la priorité s'affiche")
    func externalChangesAreKept() async throws {
        let services = try AppServices.inMemory()
        let (model, known) = try await open(TaskItem(title: "Appeler"), in: services)

        var remote = known
        remote.priority = .high
        remote.status = .done
        remote.completedAt = known.updatedAt.addingTimeInterval(60)
        remote.updatedAt = known.updatedAt.addingTimeInterval(60)
        try await services.tasks.save(remote)

        model.title = "Appeler le dentiste"
        await model.flush()

        #expect(model.priority == .high)
        let stored = try #require(try await services.tasks.task(id: known.id))
        #expect(stored.title == "Appeler le dentiste")
        #expect(stored.status == .done)
        #expect(stored.priority == .high)
    }

    @Test("Afficher un changement venu d'ailleurs ne relance pas d'enregistrement")
    func adoptingIsNotAnEdit() async throws {
        let services = try AppServices.inMemory()
        let (model, known) = try await open(TaskItem(title: "Arroser"), in: services)

        var remote = known
        remote.details = "Les plantes du balcon"
        remote.updatedAt = known.updatedAt.addingTimeInterval(60)
        try await services.tasks.save(remote)

        model.title = "Arroser les plantes"
        await model.flush()
        #expect(model.details == "Les plantes du balcon")

        let written = try #require(try await services.tasks.task(id: known.id)).updatedAt
        await model.flush()
        #expect(try await services.tasks.task(id: known.id)?.updatedAt == written)
    }

    @Test("Annuler l'attente d'un enregistrement, comme en fermant l'écran, n'annule jamais l'écriture")
    func cancelledWaitStillWrites() async throws {
        let services = try AppServices.inMemory()
        let (model, known) = try await open(TaskItem(title: "Courses"), in: services)
        model.title = "Courses du samedi"

        let waiting = Task { await model.flush() }
        waiting.cancel()
        await waiting.value

        #expect(try await services.tasks.task(id: known.id)?.title == "Courses du samedi")
    }

    @Test("Un rythme choisi est enregistré")
    func chosenRecurrenceIsSaved() async throws {
        let services = try AppServices.inMemory()
        let due = Calendar.current.startOfDay(for: .now)
        let (model, known) = try await open(TaskItem(title: "Arroser", dueAt: due), in: services)

        model.recurrence = .weekly
        await model.flush()

        let stored = try #require(try await services.tasks.task(id: known.id))
        #expect(stored.recurrence == .weekly)
        #expect(stored.dueAt == due)
    }

    @Test("Retirer l'échéance retire le rythme, car une tâche qui revient a toujours une échéance")
    func removingTheDueDateClearsTheRecurrence() async throws {
        let services = try AppServices.inMemory()
        let due = Calendar.current.startOfDay(for: .now)
        let (model, known) = try await open(TaskItem(title: "Arroser", dueAt: due, recurrence: .daily), in: services)

        model.dueDate = nil
        await model.flush()

        let stored = try #require(try await services.tasks.task(id: known.id))
        #expect(stored.dueAt == nil)
        #expect(stored.recurrence == nil)
    }

    @Test("Déplacer un élément de la liste change l'ordre et l'ordre est enregistré (D107)")
    func movedChecklistItemKeepsItsPlace() async throws {
        let services = try AppServices.inMemory()
        var task = TaskItem(title: "Courses")
        task.checklist = ["Pain", "Lait", "Oeufs"].map { ChecklistItem(title: $0) }
        let (model, known) = try await open(task, in: services)

        // Le premier élément est lâché tout en bas, puis le dernier est lâché tout en haut.
        model.dropChecklistItem(model.checklist[0].id, at: 3)
        #expect(model.checklist.map(\.title) == ["Lait", "Oeufs", "Pain"])
        model.moveChecklistItems(from: IndexSet(integer: 2), to: 0)
        #expect(model.checklist.map(\.title) == ["Pain", "Lait", "Oeufs"])
        model.dropChecklistItem(model.checklist[0].id, at: 2)
        await model.flush()

        let stored = try #require(try await services.tasks.task(id: known.id))
        #expect(stored.checklist.map(\.title) == ["Lait", "Pain", "Oeufs"])
    }

    @Test("Lâcher un élément qui n'est pas de la liste ne change rien")
    func foreignChecklistDropIsIgnored() async throws {
        let services = try AppServices.inMemory()
        var task = TaskItem(title: "Courses")
        task.checklist = ["Pain", "Lait"].map { ChecklistItem(title: $0) }
        let (model, _) = try await open(task, in: services)

        model.dropChecklistItem(UUID(), at: 0)
        #expect(model.checklist.map(\.title) == ["Pain", "Lait"])
    }
}
