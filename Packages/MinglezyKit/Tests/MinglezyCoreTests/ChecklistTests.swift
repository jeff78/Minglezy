import Foundation
import GRDB
import Testing

@testable import MinglezyCore

/// La liste d'éléments d'une tâche (décision D65).
@Suite("Liste d'éléments d'une tâche")
struct ChecklistTests {
    private let milk = ChecklistItem(title: "Lait")
    private let bread = ChecklistItem(title: "Pain", isDone: true)

    @Test("La liste est enregistrée et relue dans l'ordre")
    func roundTripsInTheDatabase() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Courses", checklist: [milk, bread])
        try await services.tasks.save(task)

        let read = try #require(try await services.tasks.task(id: task.id))
        #expect(read.checklist == [milk, bread])
        #expect(read.checklist.progress == (1, 2))
    }

    @Test("Une tâche sans liste en a une vide")
    func emptyByDefault() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Appeler")
        try await services.tasks.save(task)
        #expect(try await services.tasks.task(id: task.id)?.checklist == [])
    }

    @Test("La migration garde les tâches existantes, avec une liste vide")
    func migrationKeepsExistingTasks() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        try AppDatabase.migrator.migrate(queue, upTo: "v6-recurrence")
        try queue.write { db in
            try db.execute(
                sql: """
                    INSERT INTO task (id, createdAt, updatedAt, title, details, priority, status, isFavorite)
                    VALUES (?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000', 'Appeler', '', 1, 'todo', 0)
                    """,
                arguments: [UUID()]
            )
        }
        _ = try AppDatabase(queue)

        let tasks = try queue.read { try TaskItem.fetchAll($0) }
        #expect(tasks.map(\.title) == ["Appeler"])
        #expect(tasks.first?.checklist == [])
    }

    @Test("Une tâche qui revient repart d'une liste à refaire")
    func recurringTaskResetsItsChecklist() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        let due = calendar.date(from: DateComponents(year: 2026, month: 11, day: 5)) ?? .now
        let task = TaskItem(title: "Courses", dueAt: due, recurrence: .weekly, checklist: [milk, bread])

        let rolled = try #require(task.rolledForward(now: due, calendar: calendar))
        #expect(rolled.checklist.map(\.title) == ["Lait", "Pain"])
        #expect(rolled.checklist.allSatisfy { !$0.isDone })
    }

    @Test("Une liste changée ailleurs et laissée telle quelle ici est gardée, une liste modifiée ici l'emporte")
    func mergeFollowsTheBaseUnlessEditedHere() async throws {
        let services = try AppServices.inMemory()
        let original = TaskItem(title: "Courses", checklist: [milk])
        try await services.tasks.save(original)
        let known = try #require(try await services.tasks.task(id: original.id))

        // Un autre appareil ajoute du pain.
        var elsewhere = known
        elsewhere.checklist = [milk, bread]
        elsewhere.updatedAt = known.updatedAt.addingTimeInterval(60)
        try await services.tasks.save(elsewhere)

        // Ici, on change seulement le titre : la liste du reste de la base est conservée.
        var titleOnly = known
        titleOnly.title = "Courses du samedi"
        titleOnly.updatedAt = known.updatedAt.addingTimeInterval(120)
        let kept = try await services.tasks.saveEdited(titleOnly, basedOn: known)
        #expect(kept.checklist == [milk, bread])

        // Ici, on modifie la liste : elle l'emporte.
        var edited = kept
        edited.checklist = [milk]
        edited.updatedAt = kept.updatedAt.addingTimeInterval(60)
        let saved = try await services.tasks.saveEdited(edited, basedOn: kept)
        #expect(saved.checklist == [milk])
    }

    @Test("Le texte de synchronisation d'une liste vide est absent, un texte illisible donne une liste vide")
    func syncText() {
        #expect([ChecklistItem]().syncText == nil)
        let text = [milk, bread].syncText
        #expect([ChecklistItem](syncText: text) == [milk, bread])
        #expect([ChecklistItem](syncText: "pas du JSON") == [])
        #expect([ChecklistItem](syncText: nil) == [])
    }

    @Test("L'export Markdown et CSV reprend les éléments")
    func export() {
        let task = TaskItem(title: "Courses", checklist: [milk, bread])
        let markdown = TaskExport.markdown([task]) { _ in nil }
        #expect(markdown.contains("- [ ] Courses\n  - [ ] Lait\n  - [x] Pain"))
        let csv = TaskExport.csv([task], spaceName: { _ in nil }, noteTitle: { _ in nil })
        #expect(csv.contains("\"[ ] Lait\n[x] Pain\""))
    }
}
