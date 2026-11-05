import Foundation
import Testing

@testable import MinglezyCore

private let moment = Date(timeIntervalSince1970: 1_790_000_000)

private func note(_ title: String, _ blocks: [NoteBlock] = []) -> Note {
    var note = Note(title: title, now: moment)
    note.setBlocks(blocks)
    return note
}

@Suite("Tâches liées aux notes")
struct LinkedTaskTests {
    @Test("Les tâches d'une note sont celles qui en viennent, ouvertes ou terminées, sans la corbeille")
    func observesTheTasksOfANote() async throws {
        let services = try AppServices.inMemory()
        let mine = note("Réunion", [NoteBlock(text: "Notes")])
        let other = note("Autre", [NoteBlock(text: "Notes")])
        try await services.notes.save(mine)
        try await services.notes.save(other)

        let open = TaskItem(title: "Ouverte", sourceNoteId: mine.id)
        let finished = TaskItem(title: "Finie", sourceNoteId: mine.id)
        let trashed = TaskItem(title: "Supprimée", sourceNoteId: mine.id)
        let elsewhere = TaskItem(title: "Ailleurs", sourceNoteId: other.id)
        let free = TaskItem(title: "Libre")
        for task in [open, finished, trashed, elsewhere, free] { try await services.tasks.save(task) }
        try await services.tasks.setDone(true, id: finished.id)
        try await services.tasks.trash(id: trashed.id)

        var iterator = services.tasks.observeTasks(ofNote: mine.id).makeAsyncIterator()
        let tasks = try #require(try await iterator.next())

        #expect(Set(tasks.map(\.title)) == ["Ouverte", "Finie"])
        #expect(tasks.first { $0.title == "Finie" }?.status == .done)
    }

    @Test("Terminer une tâche est vu par la note qui l'observe")
    func completionIsObserved() async throws {
        let services = try AppServices.inMemory()
        let source = note("Réunion", [NoteBlock(text: "Notes")])
        try await services.notes.save(source)
        let task = TaskItem(title: "Appeler Marie", sourceNoteId: source.id)
        try await services.tasks.save(task)

        var iterator = services.tasks.observeTasks(ofNote: source.id).makeAsyncIterator()
        let before = try #require(try await iterator.next())
        #expect(before.first?.status == .todo)

        try await services.tasks.setDone(true, id: task.id)
        let after = try #require(try await iterator.next())
        #expect(after.first?.status == .done)
    }

    @Test("Le titre de la note d'origine : le titre, sinon la première ligne, et rien pour une note supprimée ou vide")
    func originTitles() async throws {
        let services = try AppServices.inMemory()
        let titled = note("Réunion client", [NoteBlock(text: "Ordre du jour")])
        let untitled = note("", [NoteBlock(kind: .heading, text: ""), NoteBlock(text: "Liste de courses"), NoteBlock(text: "Pain")])
        let trashed = note("Brouillon", [NoteBlock(text: "Texte")])
        let unused = note("Sans tâche", [NoteBlock(text: "Texte")])
        for source in [titled, untitled, trashed, unused] { try await services.notes.save(source) }
        for source in [titled, untitled, trashed] {
            try await services.tasks.save(TaskItem(title: "Depuis \(source.id)", sourceNoteId: source.id))
        }
        try await services.notes.trash(id: trashed.id)
        // Une tâche sans note, ou dont la note n'existe pas, n'a pas de titre d'origine.
        try await services.tasks.save(TaskItem(title: "Libre"))
        try await services.tasks.save(TaskItem(title: "Orpheline", sourceNoteId: UUID()))

        var iterator = services.notes.observeOriginTitles().makeAsyncIterator()
        let titles = try #require(try await iterator.next())

        #expect(titles == [titled.id: "Réunion client", untitled.id: "Liste de courses"])
    }

    @Test("Une longue note n'est lue que par son début pour trouver son titre")
    func longNoteTitleComesFromTheStart() async throws {
        let services = try AppServices.inMemory()
        let long = note("", [NoteBlock(text: "Début de la note")] + (0..<500).map { NoteBlock(text: "Ligne \($0) avec du texte") })
        try await services.notes.save(long)
        try await services.tasks.save(TaskItem(title: "Une tâche", sourceNoteId: long.id))

        var iterator = services.notes.observeOriginTitles().makeAsyncIterator()
        let titles = try #require(try await iterator.next())
        #expect(titles[long.id] == "Début de la note")
    }

    @Test("Dans l'export, une case liée prend l'état de sa tâche, et garde le sien sans tâche")
    func exportUsesTheTaskState() {
        let doneTask = UUID()
        let openTask = UUID()
        let missing = UUID()
        let source = note(
            "Plan",
            [
                NoteBlock(kind: .checkbox, text: "Faite ailleurs", isChecked: false, taskId: doneTask),
                NoteBlock(kind: .checkbox, text: "Rouverte ailleurs", isChecked: true, taskId: openTask),
                NoteBlock(kind: .checkbox, text: "Tâche absente", isChecked: true, taskId: missing),
                NoteBlock(kind: .checkbox, text: "Ordinaire", isChecked: false),
            ]
        )
        let markdown = NoteMarkdown.render(source, imagePath: { _ in nil }, taskIsDone: { [doneTask: true, openTask: false][$0] })
        #expect(markdown.contains("- [x] Faite ailleurs"))
        #expect(markdown.contains("- [ ] Rouverte ailleurs"))
        #expect(markdown.contains("- [x] Tâche absente"))
        #expect(markdown.contains("- [ ] Ordinaire"))
    }
}
