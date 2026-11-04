import Foundation
import Testing

@testable import MinglezyCore

/// L'enregistrement d'une tâche depuis son écran, quand elle a changé ailleurs pendant l'édition (décision D30).
@Suite("Tâche modifiée ailleurs pendant l'édition")
struct TaskEditingTests {
    /// Une tâche enregistrée puis relue, telle que l'écran la connaît à l'ouverture.
    private func opened(_ task: TaskItem, in services: AppServices) async throws -> TaskItem {
        try await services.tasks.save(task)
        return try #require(try await services.tasks.task(id: task.id))
    }

    @Test("Une tâche terminée sur un autre appareil reste terminée quand on change son titre ici")
    func completionElsewhereIsKept() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let known = try await opened(TaskItem(title: "Appeler", reminderAt: .now.addingTimeInterval(86_400)), in: services)
        try await services.tasks.setDone(true, id: known.id, now: known.updatedAt.addingTimeInterval(60))

        var edited = known
        edited.title = "Appeler le dentiste"
        edited.updatedAt = .now
        let saved = try await services.tasks.saveEdited(edited, basedOn: known)

        #expect(saved.title == "Appeler le dentiste")
        #expect(saved.status == .done)
        #expect(saved.completedAt != nil)
        // Terminée, elle ne sonne plus.
        #expect(ReminderPlan.fireDate(for: try #require(spy.calls.last)) == nil)
    }

    @Test("Les champs changés ailleurs et laissés tels quels ici sont gardés")
    func untouchedFieldsFollowTheBase() async throws {
        let services = try AppServices.inMemory()
        let space = Space(kind: .folder, name: "Maison")
        try await services.spaces.save(space)
        let known = try await opened(TaskItem(title: "Peindre"), in: services)

        var remote = known
        remote.details = "Acheter du blanc cassé"
        remote.isFavorite = true
        remote.spaceId = space.id
        remote.dueAt = Calendar.current.startOfDay(for: .now)
        remote.updatedAt = known.updatedAt.addingTimeInterval(60)
        try await services.tasks.save(remote)

        var edited = known
        edited.title = "Peindre la cuisine"
        let saved = try await services.tasks.saveEdited(edited, basedOn: known)

        #expect(saved.title == "Peindre la cuisine")
        #expect(saved.details == "Acheter du blanc cassé")
        #expect(saved.isFavorite)
        #expect(saved.spaceId == space.id)
        #expect(saved.dueAt == remote.dueAt)
    }

    @Test("Un champ modifié des deux côtés garde la valeur de l'écran, la plus récente")
    func editorWinsOnTheSameField() async throws {
        let services = try AppServices.inMemory()
        let known = try await opened(TaskItem(title: "Réviser", priority: .medium), in: services)

        var remote = known
        remote.priority = .low
        remote.updatedAt = known.updatedAt.addingTimeInterval(60)
        try await services.tasks.save(remote)

        var edited = known
        edited.priority = .high
        #expect(try await services.tasks.saveEdited(edited, basedOn: known).priority == .high)
    }

    @Test("Sans changement ailleurs, ou pour une tâche neuve, l'écran enregistre tout tel quel")
    func plainSave() async throws {
        let services = try AppServices.inMemory()
        let fresh = TaskItem(title: "Nouvelle")
        #expect(try await services.tasks.saveEdited(fresh, basedOn: nil).title == "Nouvelle")

        let known = try #require(try await services.tasks.task(id: fresh.id))
        var edited = known
        edited.title = "Renommée"
        edited.details = "Avec des détails"
        edited.isFavorite = true
        let saved = try await services.tasks.saveEdited(edited, basedOn: known)
        #expect(saved.title == "Renommée")
        #expect(saved.details == "Avec des détails")
        #expect(saved.isFavorite)
    }
}
