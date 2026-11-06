import CryptoKit
import Foundation
import Testing

@testable import MinglezyCore
@testable import MinglezyFeatures

/// L'éditeur d'une note verrouillée : en mémoire elle est lisible, mais seul son contenu chiffré arrive dans la base.
@MainActor
@Suite("Éditeur d'une note verrouillée")
struct NoteLockEditorTests {
    private let secret = "Code du coffre 4821"
    private let key = SymmetricKey(size: .bits256)

    private func storedNote(_ services: AppServices, title: String = "Coffre", text: String? = nil) async throws -> Note {
        var note = Note(title: title)
        note.setBlocks([NoteBlock(text: text ?? secret)])
        try await services.notes.save(note)
        return note
    }

    @Test("Verrouiller une note écrit son contenu chiffré, sans texte en clair")
    func lockEncryptsStoredContent() async throws {
        let services = try AppServices.inMemory()
        let note = try await storedNote(services)
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)

        #expect(model.lock(with: key))
        #expect(model.isLocked)
        await model.flush()

        let stored = try #require(try await services.notes.note(id: note.id))
        #expect(stored.isLocked)
        #expect(stored.plainText.isEmpty)
        #expect(!stored.blocks.contains("4821"))
        #expect(stored.title == "Coffre")
        #expect(try stored.opened(with: key).plainText == secret)
        #expect(try await services.search.search("4821").isEmpty)
    }

    @Test("Une note sans titre prend sa première ligne pour titre en se verrouillant")
    func lockGivesATitle() async throws {
        let services = try AppServices.inMemory()
        let note = try await storedNote(services, title: "")
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)
        model.lock(with: key)
        await model.flush()
        #expect(try await services.notes.note(id: note.id)?.title == secret)
        #expect(model.title == secret)
    }

    @Test("Une case liée à une tâche empêche de verrouiller")
    func linkedTaskBlocksLock() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Courses")
        note.setBlocks([NoteBlock(kind: .checkbox, text: "Pain", taskId: UUID())])
        try await services.notes.save(note)
        let model = NoteEditorModel(note: note, notes: services.notes, isNew: false)

        #expect(model.hasLinkedTasks)
        #expect(!model.lock(with: key))
        #expect(!model.isLocked)
        await model.flush()
        #expect(try await services.notes.note(id: note.id)?.isLocked == false)
    }

    @Test("Modifier une note verrouillée ouverte l'enregistre toujours chiffrée")
    func editingStaysEncrypted() async throws {
        let services = try AppServices.inMemory()
        let plain = try await storedNote(services)
        try await services.notes.save(plain.sealed(with: key))
        let sealed = try #require(try await services.notes.note(id: plain.id))
        let unlocked = try #require(UnlockedNote(sealed: sealed, key: key))
        let model = NoteEditorModel(note: sealed, notes: services.notes, isNew: false, unlocked: unlocked)

        #expect(model.blocks.first?.text == secret)
        model.title = "Coffre de la banque"
        model.captureContent()
        await model.flush()

        let stored = try #require(try await services.notes.note(id: plain.id))
        #expect(stored.isLocked)
        #expect(stored.title == "Coffre de la banque")
        #expect(!stored.blocks.contains("4821"))
        #expect(try stored.opened(with: key).plainText == secret)
        // Un seul exemplaire : l'enregistrement n'a pas pris le sien pour une modification venue d'ailleurs.
        #expect(try await services.database.reader.read { try Note.fetchCount($0) } == 1)
    }

    @Test("Plusieurs enregistrements d'affilée d'une note verrouillée ne créent pas de copie en conflit")
    func repeatedSavesMakeNoConflict() async throws {
        let services = try AppServices.inMemory()
        let plain = try await storedNote(services)
        try await services.notes.save(plain.sealed(with: key))
        let sealed = try #require(try await services.notes.note(id: plain.id))
        let unlocked = try #require(UnlockedNote(sealed: sealed, key: key))
        let model = NoteEditorModel(note: sealed, notes: services.notes, isNew: false, unlocked: unlocked)

        for title in ["Un", "Deux", "Trois"] {
            model.title = title
            model.captureContent()
            await model.flush()
        }
        #expect(try await services.database.reader.read { try Note.fetchCount($0) } == 1)
        #expect(try await services.notes.note(id: plain.id)?.title == "Trois")
    }

    @Test("Retirer le verrou remet le contenu en clair, cherchable")
    func removeLockRestoresContent() async throws {
        let services = try AppServices.inMemory()
        let plain = try await storedNote(services)
        try await services.notes.save(plain.sealed(with: key))
        let sealed = try #require(try await services.notes.note(id: plain.id))
        let unlocked = try #require(UnlockedNote(sealed: sealed, key: key))
        let model = NoteEditorModel(note: sealed, notes: services.notes, isNew: false, unlocked: unlocked)

        model.removeLock()
        #expect(!model.isLocked)
        await model.flush()

        let stored = try #require(try await services.notes.note(id: plain.id))
        #expect(!stored.isLocked)
        #expect(stored.plainText == secret)
        #expect(try await services.search.search("4821").count == 1)
    }

    @Test("Une mauvaise clé n'ouvre pas la note")
    func wrongKeyDoesNotOpen() throws {
        var note = Note(title: "Coffre")
        note.setBlocks([NoteBlock(text: secret)])
        let sealed = try note.sealed(with: key)
        #expect(UnlockedNote(sealed: sealed, key: SymmetricKey(size: .bits256)) == nil)
    }
}
