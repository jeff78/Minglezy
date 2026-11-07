import CryptoKit
import Foundation
import Testing

@testable import MinglezyCore

/// Créer ou compléter une note sans ouvrir l'app, par Siri ou Raccourcis (décision D119).
@Suite("Notes rapides (Siri)")
struct QuickNoteTests {
    private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

    @Test("Une note créée a son titre et une ligne par bloc, sans lignes vides")
    func create() async throws {
        let services = try AppServices.inMemory()
        let note = try await services.notes.createQuickNote(title: "  Courses ", text: "Pain\n\n  Lait  \r\nBeurre", now: fixed)
        let stored = try #require(try await services.notes.note(id: note.id))
        #expect(stored.title == "Courses")
        #expect(stored.blockList.map(\.text) == ["Pain", "Lait", "Beurre"])
        #expect(stored.plainText == "Pain\nLait\nBeurre")
        #expect(stored.spaceId == nil)
    }

    @Test("Sans titre, la première ligne en tient lieu. Sans rien, c'est refusé")
    func untitledAndEmpty() async throws {
        let services = try AppServices.inMemory()
        let note = try await services.notes.createQuickNote(text: "Appeler le garage")
        #expect(note.suggestedTitle == "Appeler le garage")
        await #expect(throws: QuickNoteError.emptyText) { try await services.notes.createQuickNote(text: " \n ") }
        // Un titre seul suffit.
        let onlyTitle = try await services.notes.createQuickNote(title: "Idée", text: "")
        #expect(onlyTitle.blockList.isEmpty)
    }

    @Test("La note va dans le dossier choisi, ou à la racine si le dossier a disparu")
    func folders() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(name: "Maison", now: fixed)
        try await services.spaces.save(folder)
        #expect(try await services.notes.createQuickNote(text: "Dans Maison", spaceId: folder.id).spaceId == folder.id)
        #expect(try await services.notes.createQuickNote(text: "Dossier inconnu", spaceId: UUID()).spaceId == nil)

        try await services.spaces.trash(id: folder.id)
        #expect(try await services.notes.createQuickNote(text: "Dossier à la corbeille", spaceId: folder.id).spaceId == nil)
    }

    @Test("Un dossier partagé en lecture seule refuse la note")
    func readOnlyFolder() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(name: "Reçu", now: fixed)
        try await services.spaces.save(folder)
        try await services.shares.save(ShareInfo(itemId: folder.id, kind: ShareInfo.spaceKind, role: .readOnly, origin: "z"))
        await #expect(throws: ReadOnlyError.self) { try await services.notes.createQuickNote(text: "Non", spaceId: folder.id) }

        try await services.shares.save(ShareInfo(itemId: folder.id, kind: ShareInfo.spaceKind, role: .readWrite, origin: "z"))
        #expect(try await services.notes.createQuickNote(text: "Oui", spaceId: folder.id).spaceId == folder.id)
    }

    @Test("Le texte ajouté arrive à la fin de la note, un paragraphe par ligne, et la note remonte")
    func append() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Liste", now: fixed)
        note.setBlocks([NoteBlock(kind: .bullet, text: "Pain")])
        try await services.notes.save(note)

        let later = fixed.addingTimeInterval(3600)
        let updated = try await services.notes.appendQuickText("Lait\nBeurre", toNote: note.id, now: later)
        let stored = try #require(try await services.notes.note(id: note.id))
        #expect(stored.blockList.map(\.text) == ["Pain", "Lait", "Beurre"])
        #expect(stored.blockList.first?.kind == .bullet, "Le contenu d'avant est intact")
        #expect(stored.title == "Liste")
        #expect(updated.updatedAt == later)
        #expect(stored.updatedAt.timeIntervalSince1970.rounded() == later.timeIntervalSince1970)
    }

    @Test("On n'ajoute rien à une note verrouillée, introuvable, à la corbeille ou en lecture seule")
    func appendRefusals() async throws {
        let services = try AppServices.inMemory()
        var locked = Note(title: "Secret", now: fixed)
        locked.setBlocks([NoteBlock(text: "Code")])
        locked = try locked.sealed(with: SymmetricKey(size: .bits256))
        let trashed = Note(title: "Vieille", now: fixed)
        let readOnly = Note(title: "Lecture", now: fixed)
        for item in [locked, trashed, readOnly] { try await services.notes.save(item) }
        try await services.notes.trash(id: trashed.id)
        try await services.shares.save(ShareInfo(itemId: readOnly.id, role: .readOnly, origin: "z"))

        await #expect(throws: QuickNoteError.locked) { try await services.notes.appendQuickText("x", toNote: locked.id) }
        await #expect(throws: QuickNoteError.notFound) { try await services.notes.appendQuickText("x", toNote: trashed.id) }
        await #expect(throws: QuickNoteError.notFound) { try await services.notes.appendQuickText("x", toNote: UUID()) }
        await #expect(throws: ReadOnlyError.self) { try await services.notes.appendQuickText("x", toNote: readOnly.id) }
        await #expect(throws: QuickNoteError.emptyText) { try await services.notes.appendQuickText("  ", toNote: readOnly.id) }
        // La note verrouillée est restée chiffrée.
        #expect(try #require(try await services.notes.note(id: locked.id)).isLocked)
    }

    @Test("Siri ne propose que les notes où il peut écrire")
    func targets() async throws {
        let services = try AppServices.inMemory()
        var courses = Note(title: "Courses", now: fixed)
        courses.setBlocks([NoteBlock(text: "x")])
        var lecture = Note(title: "Courses en lecture", now: fixed)
        lecture.setBlocks([NoteBlock(text: "x")])
        var secret = Note(title: "Courses secrètes", now: fixed)
        secret.setBlocks([NoteBlock(text: "x")])
        secret = try secret.sealed(with: SymmetricKey(size: .bits256))
        for item in [courses, lecture, secret] { try await services.notes.save(item) }
        try await services.shares.save(ShareInfo(itemId: lecture.id, role: .readOnly, origin: "z"))

        #expect(try await services.notes.quickNoteTargets(matching: "courses").map(\.title) == ["Courses"])
        #expect(try await services.notes.quickNoteTargets(matching: "").map(\.title) == ["Courses"])
    }

    @Test("Les dossiers proposés : vivants, modifiables, par nom, recherche sans accents")
    func folderChoices() async throws {
        let services = try AppServices.inMemory()
        let maison = Space(name: "Maison", now: fixed)
        let travail = Space(name: "Éléonore", now: fixed)
        let corbeille = Space(name: "Vieux", now: fixed)
        let lecture = Space(name: "Lecture seule", now: fixed)
        for item in [maison, travail, corbeille, lecture] { try await services.spaces.save(item) }
        try await services.spaces.trash(id: corbeille.id)
        try await services.shares.save(ShareInfo(itemId: lecture.id, kind: ShareInfo.spaceKind, role: .readOnly, origin: "z"))

        #expect(try await services.spaces.quickFolders().map(\.name).sorted() == ["Maison", "Éléonore"].sorted())
        #expect(try await services.spaces.quickFolders(matching: "eleonore").map(\.name) == ["Éléonore"])
        #expect(try await services.spaces.quickFolders(ids: [maison.id, corbeille.id]).map(\.name) == ["Maison"])
    }
}
