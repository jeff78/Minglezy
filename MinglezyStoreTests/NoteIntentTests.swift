import AppIntents
import Foundation
import MinglezyCore
import Testing

@testable import Minglezy

/// Les intentions de Siri et de Raccourcis (décision D119), exécutées contre de vrais services en mémoire.
@Suite("Intentions Siri", .serialized)
struct NoteIntentTests {
    private func install() throws -> AppServices {
        let services = try AppServices.inMemory()
        IntentServices.current = services
        return services
    }

    @Test("« Créer une note » écrit la note et le dit")
    func create() async throws {
        let services = try install()
        var intent = CreateNoteIntent()
        intent.text = "Appeler le garage\nDemander un devis"
        intent.noteTitle = "Voiture"
        _ = try await intent.perform()

        let notes = try await services.search.search("Voiture")
        #expect(notes.count == 1)
        let hit = try #require(notes.first)
        let stored = try #require(try await services.notes.note(id: hit.id))
        #expect(stored.title == "Voiture")
        #expect(stored.blockList.map(\.text) == ["Appeler le garage", "Demander un devis"])
    }

    @Test("Un dossier choisi reçoit la note")
    func createInFolder() async throws {
        let services = try install()
        let folder = Space(name: "Maison")
        try await services.spaces.save(folder)
        var intent = CreateNoteIntent()
        intent.text = "Changer l'ampoule"
        intent.folder = FolderEntity(id: folder.id, name: folder.name)
        _ = try await intent.perform()

        let contents = try await services.spaces.quickFolders(matching: "Mai")
        #expect(contents.map(\.id) == [folder.id])
        let hits = try await services.search.search("ampoule")
        let hit = try #require(hits.first)
        let stored = try #require(try await services.notes.note(id: hit.id))
        #expect(stored.spaceId == folder.id)
    }

    @Test("Sans texte, Siri dit qu'il n'y a rien à écrire")
    func createEmpty() async throws {
        _ = try install()
        var intent = CreateNoteIntent()
        intent.text = "  "
        await #expect(throws: QuickNoteIntentError.empty) { _ = try await intent.perform() }
    }

    @Test("« Ajouter à une note » complète la note choisie")
    func append() async throws {
        let services = try install()
        var note = Note(title: "Courses")
        note.setBlocks([NoteBlock(text: "Pain")])
        try await services.notes.save(note)

        var intent = AppendToNoteIntent()
        intent.note = NoteEntity(id: note.id, title: "Courses")
        intent.text = "Lait"
        _ = try await intent.perform()
        #expect(try #require(try await services.notes.note(id: note.id)).blockList.map(\.text) == ["Pain", "Lait"])
    }

    @Test("Une note verrouillée, introuvable ou en lecture seule ne s'écrit pas, et Siri ne la propose pas")
    func refusals() async throws {
        let services = try install()
        let readOnly = Note(title: "Lecture")
        try await services.notes.save(readOnly)
        try await services.shares.save(ShareInfo(itemId: readOnly.id, role: .readOnly, origin: "z"))

        var intent = AppendToNoteIntent()
        intent.note = NoteEntity(id: readOnly.id, title: "Lecture")
        intent.text = "x"
        await #expect(throws: QuickNoteIntentError.readOnly) { _ = try await intent.perform() }

        intent.note = NoteEntity(id: UUID(), title: "Disparue")
        await #expect(throws: QuickNoteIntentError.notFound) { _ = try await intent.perform() }

        #expect(try await NoteQuery().entities(matching: "Lecture").isEmpty)
        #expect(try await NoteQuery().entities(for: [readOnly.id]).isEmpty)
    }

    @Test("Les entités proposées sont les notes et dossiers où l'on peut écrire")
    func entities() async throws {
        let services = try install()
        var note = Note(title: "Idées")
        note.setBlocks([NoteBlock(text: "x")])
        try await services.notes.save(note)
        let folder = Space(name: "Projets")
        try await services.spaces.save(folder)

        #expect(try await NoteQuery().suggestedEntities().map(\.title) == ["Idées"])
        #expect(try await NoteQuery().entities(for: [note.id]).map(\.id) == [note.id])
        #expect(try await FolderQuery().suggestedEntities().map(\.name) == ["Projets"])
        #expect(try await FolderQuery().entities(matching: "proj").map(\.id) == [folder.id])
    }
}
