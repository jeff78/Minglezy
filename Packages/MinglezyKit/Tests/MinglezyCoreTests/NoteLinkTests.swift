import CryptoKit
import Foundation
import Testing

@testable import MinglezyCore

/// Les liens d'une note vers une autre (décision D119).
@Suite("Liens entre notes")
struct NoteLinkTests {
    private func note(_ title: String, text: String = "Du texte", now: Date = .now) -> Note {
        var note = Note(title: title, now: now)
        note.setBlocks([NoteBlock(text: text)])
        return note
    }

    @Test("Un lien s'enregistre dans le bloc, et un bloc sans lien ne change pas de forme")
    func coding() throws {
        let id = UUID()
        let span = NoteBlock.Span(location: 2, length: 3, noteLink: id.uuidString)
        let data = try JSONEncoder().encode(NoteBlock(text: "Vu Abc", spans: [span]))
        let decoded = try JSONDecoder().decode(NoteBlock.self, from: data)
        #expect(decoded.spans == [span])
        #expect(String(decoding: data, as: UTF8.self).contains("\"note\":\"\(id.uuidString)\""))

        let plain = try JSONEncoder().encode(NoteBlock(text: "Rien", spans: [NoteBlock.Span(location: 0, length: 1, style: .bold)]))
        #expect(!String(decoding: plain, as: UTF8.self).contains("\"note\""))
    }

    @Test("Un lien est gardé même sans mise en forme, et deux liens voisins ne fusionnent pas")
    func cleaning() {
        let one = UUID().uuidString
        let two = UUID().uuidString
        let spans = [
            NoteBlock.Span(location: 0, length: 3, noteLink: one),
            NoteBlock.Span(location: 3, length: 3, noteLink: two),
            NoteBlock.Span(location: 6, length: 2, style: .bold),
            NoteBlock.Span(location: 8, length: 2, style: .bold),
        ]
        let cleaned = NoteBlock.cleaned(spans, textLength: 10)
        #expect(cleaned.count == 3)
        #expect(cleaned[0].noteLink == one && cleaned[1].noteLink == two)
        #expect(cleaned[2] == NoteBlock.Span(location: 6, length: 4, style: .bold))
    }

    @Test("L'adresse d'une note se relit, les autres adresses sont refusées")
    func addresses() throws {
        let id = UUID()
        let url = NoteLink.url(for: id)
        #expect(url.absoluteString == "minglezy://note/\(id.uuidString)")
        #expect(NoteLink.noteId(in: url) == id)
        #expect(NoteLink.noteId(in: try #require(URL(string: "https://example.com/note/\(id.uuidString)"))) == nil)
        #expect(NoteLink.noteId(in: try #require(URL(string: "minglezy://tache/\(id.uuidString)"))) == nil)
        #expect(NoteLink.noteId(in: try #require(URL(string: "minglezy://note/pas-un-id"))) == nil)
    }

    @Test("Le Markdown d'un lien est une adresse que l'app rouvre")
    func markdown() {
        let id = UUID()
        var source = Note(title: "Plan", now: .now)
        source.setBlocks([
            NoteBlock(text: "Voir Courses demain", spans: [NoteBlock.Span(location: 5, length: 7, noteLink: id.uuidString)])
        ])
        let markdown = NoteMarkdown.render(source) { _ in nil }
        #expect(markdown.contains("Voir [Courses](minglezy://note/\(id.uuidString)) demain"))
    }

    @Test("Un lien en gras garde sa mise en forme dans le Markdown")
    func boldLink() {
        let id = UUID()
        var source = Note(title: "", now: .now)
        source.setBlocks([
            NoteBlock(text: "Courses", spans: [NoteBlock.Span(location: 0, length: 7, style: .bold, noteLink: id.uuidString)])
        ])
        #expect(NoteMarkdown.render(source) { _ in nil }.contains("[**Courses**](minglezy://note/\(id.uuidString))"))
    }

    @Test("L'état d'une note visée : titre actuel, verrouillée, à la corbeille ou absente")
    func states() async throws {
        let services = try AppServices.inMemory()
        let alive = note("Courses")
        let trashed = note("Vieille note")
        var locked = note("Secret")
        locked = try locked.sealed(with: SymmetricKey(size: .bits256))
        let missing = UUID()
        for item in [alive, trashed, locked] { try await services.notes.save(item) }
        try await services.notes.trash(id: trashed.id)

        let states = try await services.notes.linkStates(ids: [alive.id, trashed.id, locked.id, missing])
        #expect(states[alive.id] == .available(title: "Courses"))
        #expect(states[trashed.id] == .missing)
        #expect(states[locked.id] == .locked)
        #expect(states[missing] == .missing)
        #expect(try await services.notes.linkStates(ids: []).isEmpty)

        // Le titre suit la note : renommée, elle donne son nouveau titre.
        var renamed = alive
        renamed.title = "Courses de la semaine"
        try await services.notes.save(renamed)
        #expect(try await services.notes.linkStates(ids: [alive.id])[alive.id] == .available(title: "Courses de la semaine"))
    }

    @Test("Sans titre, la première ligne du texte sert de titre au lien")
    func untitledNote() async throws {
        let services = try AppServices.inMemory()
        let untitled = note("", text: "Idée du soir")
        try await services.notes.save(untitled)
        #expect(try await services.notes.linkStates(ids: [untitled.id])[untitled.id] == .available(title: "Idée du soir"))
    }

    @Test("Les notes à lier : ni elle-même, ni verrouillée, ni à la corbeille, ni vide ; recherche sans accents ni casse")
    func candidates() async throws {
        let services = try AppServices.inMemory()
        let source = note("Source")
        let courses = note("Courses de la semaine", now: Date(timeIntervalSince1970: 1_000))
        let recette = note("Recette de crêpes", now: Date(timeIntervalSince1970: 2_000))
        let trashed = note("Courses supprimées")
        let locked = try note("Courses secrètes").sealed(with: SymmetricKey(size: .bits256))
        for item in [source, courses, recette, trashed, locked, Note()] { try await services.notes.save(item) }
        try await services.notes.trash(id: trashed.id)

        let all = try await services.notes.linkCandidates(matching: "", excluding: source.id)
        #expect(all.map(\.title) == ["Recette de crêpes", "Courses de la semaine"], "Les plus récentes d'abord")

        #expect(try await services.notes.linkCandidates(matching: "COURSES", excluding: source.id).map(\.title) == ["Courses de la semaine"])
        #expect(try await services.notes.linkCandidates(matching: "crepes", excluding: source.id).map(\.title) == ["Recette de crêpes"])
        #expect(try await services.notes.linkCandidates(matching: "introuvable", excluding: source.id).isEmpty)
    }

    @Test("Au plus 50 notes sont proposées")
    func limit() async throws {
        let services = try AppServices.inMemory()
        for index in 0..<70 { try await services.notes.save(note("Note \(index)")) }
        #expect(try await services.notes.linkCandidates(matching: "", excluding: nil).count == 50)
    }
}
