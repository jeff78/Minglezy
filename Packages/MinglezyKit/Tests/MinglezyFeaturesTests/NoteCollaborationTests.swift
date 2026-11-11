import Foundation
import Testing

@testable import MinglezyCore
@testable import MinglezyFeatures

/// Écrire à plusieurs sur la même note (décision D113, jalon 3) : ce que les autres écrivent est fusionné avec la frappe en cours,
/// sans copie en conflit, et rien n'est perdu.
@MainActor
@Suite("Écrire à plusieurs dans l'éditeur")
struct NoteCollaborationTests {
    private func sharedNote(_ services: AppServices, _ texts: [String]) async throws -> Note {
        var note = Note(title: "Courses")
        note.setBlocks(texts.map { NoteBlock(kind: .paragraph, text: $0) })
        try await services.notes.save(note)
        try await services.shares.save(ShareInfo(itemId: note.id, role: .owner, shareToken: "t"))
        return note
    }

    /// Ce que fait la synchronisation quand quelqu'un d'autre modifie la note : une nouvelle version dans la base.
    private func otherPersonEdits(_ services: AppServices, _ id: UUID, writing texts: [String]) async throws -> Note {
        try await services.database.writer.write { db in
            var note = try #require(try Note.fetchOne(db, key: id))
            note.setBlocks(texts.map { NoteBlock(kind: .paragraph, text: $0) })
            note.updatedAt = note.updatedAt.addingTimeInterval(5)
            try note.update(db)
            return note
        }
    }

    @Test("Une modification des autres arrive dans la note ouverte, fusionnée avec la frappe, sans copie")
    func receiveWhileTyping() async throws {
        let services = try AppServices.inMemory()
        let note = try await sharedNote(services, ["Pain", "Lait"])
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)

        model.title = "Courses du samedi"
        let fresh = try await otherPersonEdits(services, note.id, writing: ["Pain", "Lait", "Oeufs"])
        model.receive(fresh)
        await model.flush()

        let notes = try await services.database.reader.read { try Note.fetchAll($0) }
        #expect(notes.count == 1, "Pas de copie en conflit")
        #expect(notes[0].title == "Courses du samedi", "Ce que j'ai tapé reste")
        #expect(notes[0].blockList.map(\.text) == ["Pain", "Lait", "Oeufs"], "Ce que l'autre a écrit arrive")
        #expect(model.title == "Courses du samedi")
    }

    @Test("Son propre enregistrement, vu en retour, ne change rien")
    func ownSaveIsIgnored() async throws {
        let services = try AppServices.inMemory()
        let note = try await sharedNote(services, ["Pain"])
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)
        model.title = "Nouveau titre"
        model.captureContent()
        await model.flush()

        let stored = try #require(try await services.notes.note(id: note.id))
        model.receive(stored)
        #expect(model.title == "Nouveau titre")
        await model.flush()
        #expect(try await services.database.reader.read { try Note.fetchCount($0) } == 1)
    }

    @Test("Si une autre personne écrit pendant l'enregistrement, les deux textes sont gardés, sans copie")
    func mergedAtSave() async throws {
        let services = try AppServices.inMemory()
        let note = try await sharedNote(services, ["Pain", "Lait"])
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)

        // L'autre personne écrit sans que l'éditeur l'ait encore vu, puis l'éditeur enregistre son titre.
        _ = try await otherPersonEdits(services, note.id, writing: ["Pain", "Lait", "Oeufs"])
        model.title = "Courses du samedi"
        model.captureContent()
        await model.flush()

        let notes = try await services.database.reader.read { try Note.fetchAll($0) }
        #expect(notes.count == 1, "Pas de copie en conflit")
        #expect(notes[0].title == "Courses du samedi")
        #expect(notes[0].blockList.map(\.text) == ["Pain", "Lait", "Oeufs"])
        #expect(model.title == "Courses du samedi")
    }

    @Test("Une note qui n'est pas partagée garde la règle de la copie en conflit")
    func privateNoteKeepsConflictCopies() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Journal")
        note.setBlocks([NoteBlock(kind: .paragraph, text: "Lundi")])
        try await services.notes.save(note)
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)

        _ = try await otherPersonEdits(services, note.id, writing: ["Lundi, mardi"])
        model.title = "Journal de bord"
        model.captureContent()
        await model.flush()

        #expect(try await services.database.reader.read { try Note.fetchCount($0) } == 2, "Une copie est créée, comme avant")
    }

    @Test("Remettre une ancienne version change la note pour tous, et ce qu'il y avait reste dans l'historique (D129)")
    func restoreVersion() async throws {
        let services = try AppServices.inMemory()
        let note = try await sharedNote(services, ["Pain"])
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)
        model.captureContent()
        let old = NoteVersion(
            noteId: note.id, title: "Courses", blocks: NoteContent.encode([NoteBlock(kind: .paragraph, text: "Farine")]), savedAt: .now
        )
        await model.restore(old)
        await model.flush()

        let stored = try #require(try await services.notes.note(id: note.id))
        #expect(stored.blockList.map(\.text) == ["Farine"])
        let versions = try await services.notes.versions(ofNote: note.id)
        #expect(versions.first?.plainText == "Farine")
        #expect(versions.contains { $0.plainText == "Pain" })
    }

    @Test("Remettre une version juste après avoir écrit garde le texte d'avant dans l'historique (D147)")
    func restoreRightAfterTypingKeepsCurrentText() async throws {
        let services = try AppServices.inMemory()
        let note = try await sharedNote(services, ["Pain"])
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)
        model.captureContent()
        // Une première remise écrit « Pain et lait » : c'est le texte actuel, dans la séance en cours.
        let typed = NoteVersion(
            noteId: note.id, title: "Courses", blocks: NoteContent.encode([NoteBlock(kind: .paragraph, text: "Pain et lait")]),
            savedAt: .now
        )
        await model.restore(typed)
        await model.flush()
        let start = try #require(try await services.notes.versions(ofNote: note.id).first { $0.plainText == "Pain" })

        await model.restore(start)
        await model.flush()

        let texts = try await services.notes.versions(ofNote: note.id).map(\.plainText)
        #expect(texts.first == "Pain")
        #expect(texts.contains("Pain et lait"))
    }
}
