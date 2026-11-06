import CryptoKit
import Foundation
import GRDB
import Testing

@testable import MinglezyCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)
private let secret = "Code du coffre 4821"

/// Une note avec un titre et un paragraphe secret.
private func secretNote(title: String = "Coffre") -> Note {
    var note = Note(title: title, now: now)
    note.setBlocks([NoteBlock(text: secret)])
    return note
}

@Suite("Chiffrement d'une note")
struct NoteCipherTests {
    let key = SymmetricKey(size: .bits256)

    @Test("Un contenu chiffré se relit avec la même clé")
    func roundTrip() throws {
        let sealed = try NoteCipher.seal(#"[{"text":"Bonjour"}]"#, with: key)
        #expect(NoteCipher.isSealed(sealed))
        #expect(try NoteCipher.open(sealed, with: key) == #"[{"text":"Bonjour"}]"#)
    }

    @Test("Une autre clé ne l'ouvre pas")
    func wrongKey() throws {
        let sealed = try NoteCipher.seal("secret", with: key)
        #expect(throws: NoteCipher.Failure.unreadable) { try NoteCipher.open(sealed, with: SymmetricKey(size: .bits256)) }
    }

    @Test("Une enveloppe abîmée n'est pas lue")
    func tamperedEnvelope() throws {
        var sealed = try NoteCipher.seal("secret", with: key)
        sealed.removeLast(6)
        #expect(throws: NoteCipher.Failure.unreadable) { try NoteCipher.open(sealed, with: key) }
        #expect(throws: NoteCipher.Failure.notSealed) { try NoteCipher.open("[]", with: key) }
    }

    @Test("Deux chiffrements du même texte ne se ressemblent pas")
    func freshNonce() throws {
        #expect(try NoteCipher.seal("secret", with: key) != NoteCipher.seal("secret", with: key))
    }

    @Test("La note chiffrée ne garde aucun texte en clair, et se rouvre à l'identique")
    func noteRoundTrip() throws {
        let note = secretNote()
        let sealed = try note.sealed(with: key)
        #expect(sealed.isLocked)
        #expect(sealed.plainText.isEmpty)
        #expect(!sealed.blocks.contains("4821"))
        #expect(sealed.title == "Coffre")
        let opened = try sealed.opened(with: key)
        #expect(!opened.isLocked)
        #expect(opened.blocks == note.blocks)
        #expect(opened.plainText == secret)
    }

    @Test("Une case liée à une tâche empêche de verrouiller")
    func linkedTasks() {
        var note = Note(now: now)
        note.setBlocks([NoteBlock(kind: .checkbox, text: "Appeler", taskId: UUID())])
        #expect(note.hasLinkedTasks)
        #expect(!secretNote().hasLinkedTasks)
    }

    @Test("Une note chiffrée n'est pas vide")
    func sealedIsNotBlank() throws {
        #expect(try Note(now: now).sealed(with: key).isBlank == false)
    }
}

@Suite("Mot de passe des notes")
struct NoteLockServiceTests {
    private func makeService() throws -> NoteLockService {
        NoteLockService(database: try AppDatabase.inMemory(), iterations: 1_000)
    }

    @Test("Au début, il n'y a pas de mot de passe ni de clé")
    func startsEmpty() async throws {
        let service = try makeService()
        #expect(try await !service.hasPassword())
        #expect(!service.isUnlocked)
    }

    @Test("Créer le mot de passe déverrouille, verrouiller oublie la clé")
    func createThenLock() async throws {
        let service = try makeService()
        try await service.createPassword("un mot de passe")
        #expect(try await service.hasPassword())
        #expect(service.isUnlocked)
        service.lock()
        #expect(!service.isUnlocked)
    }

    @Test("Le bon mot de passe rend la même clé, un mauvais la refuse")
    func unlock() async throws {
        let database = try AppDatabase.inMemory()
        let first = NoteLockService(database: database, iterations: 1_000)
        try await first.createPassword("un mot de passe")
        let created = try #require(first.key)
        let sealed = try NoteCipher.seal("secret", with: created)

        // Un autre service sur la même base joue le rôle d'un lancement ultérieur.
        let later = NoteLockService(database: database, iterations: 1_000)
        await #expect(throws: NoteLockService.Failure.wrongPassword) { try await later.unlock(password: "autre mot de passe") }
        #expect(!later.isUnlocked)
        try await later.unlock(password: "un mot de passe")
        #expect(try NoteCipher.open(sealed, with: #require(later.key)) == "secret")
    }

    @Test("Un mot de passe trop court est refusé, et rien n'est créé")
    func tooShort() async throws {
        let service = try makeService()
        await #expect(throws: NoteLockService.Failure.tooShort) { try await service.createPassword("court") }
        #expect(try await !service.hasPassword())
    }

    @Test("Le mot de passe existant n'est jamais remplacé")
    func neverReplaced() async throws {
        let service = try makeService()
        try await service.createPassword("un mot de passe")
        await #expect(throws: NoteLockService.Failure.alreadyExists) { try await service.createPassword("un autre mot de passe") }
    }

    @Test("Sans mot de passe créé, déverrouiller échoue")
    func unlockWithoutPassword() async throws {
        let service = try makeService()
        await #expect(throws: NoteLockService.Failure.noPassword) { try await service.unlock(password: "un mot de passe") }
    }

    @Test("Un « é » d'un seul signe et de deux signes ouvrent la même clé")
    func unicodeEquivalence() async throws {
        let database = try AppDatabase.inMemory()
        let service = NoteLockService(database: database, iterations: 1_000)
        try await service.createPassword("l\u{E9}gumes du jardin")
        service.lock()
        try await service.unlock(password: "le\u{301}gumes du jardin")
        #expect(service.isUnlocked)
    }

    @Test("La base ne garde ni le mot de passe ni la clé en clair")
    func nothingInClear() async throws {
        let database = try AppDatabase.inMemory()
        let service = NoteLockService(database: database, iterations: 1_000)
        try await service.createPassword("un mot de passe")
        let master = try #require(service.key).withUnsafeBytes { Data($0) }
        let wrapped = try #require(try await database.reader.read { try Data.fetchOne($0, sql: "SELECT wrappedKey FROM noteLock") })
        #expect(wrapped.range(of: master) == nil)
        #expect(wrapped.range(of: Data("un mot de passe".utf8)) == nil)
    }
}

@Suite("Une note verrouillée dans l'app")
struct LockedNoteIntegrationTests {
    @Test("Le contenu n'entre ni dans la base en clair, ni dans la recherche, mais le titre reste cherchable")
    func notSearchable() async throws {
        let services = try AppServices.inMemory()
        try await services.noteLock.createPassword("un mot de passe")
        let key = try #require(services.noteLock.key)
        try await services.notes.save(secretNote(title: "Coffre").sealed(with: key))

        #expect(try await services.search.search("4821").isEmpty)
        #expect(try await services.search.search("coffre").count == 1)

        let stored = try #require(try await services.database.reader.read { try Note.fetchOne($0) })
        #expect(stored.isLocked)
        #expect(stored.plainText.isEmpty)
        let indexed = try await services.database.reader.read { try String.fetchAll($0, sql: "SELECT body FROM searchIndex") }
        #expect(indexed.allSatisfy { !$0.contains("4821") })
    }

    @Test("Déverrouiller une note la remet dans la recherche, la verrouiller l'en retire")
    func lockAndUnlockUpdateIndex() async throws {
        let services = try AppServices.inMemory()
        let note = secretNote()
        try await services.notes.save(note)
        #expect(try await services.search.search("4821").count == 1)

        try await services.notes.save(note.sealed(with: SymmetricKey(size: .bits256)))
        #expect(try await services.search.search("4821").isEmpty)
    }

    @Test("La liste montre le titre et le cadenas, sans aperçu ni étiquette")
    func listItem() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Coffre #banque", now: now)
        note.setBlocks([NoteBlock(text: "code \(secret) #secret")])
        try await services.notes.save(note.sealed(with: SymmetricKey(size: .bits256)))

        let items = try await services.database.reader.read { try NoteListItem.fetchAll($0, sql: NoteListItem.query) }
        let item = try #require(items.first)
        #expect(item.isLocked)
        #expect(item.title == "Coffre #banque")
        #expect(item.preview.isEmpty)
        #expect(item.tags == ["banque"])
        #expect(!item.hasChecklist && !item.hasTables && !item.hasAttachments && item.firstImageId == nil)
    }

    @Test("L'export laisse de côté les notes verrouillées")
    func exportSkipsLockedNotes() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(secretNote(title: "Publique"))
        try await services.notes.save(secretNote(title: "Privée").sealed(with: SymmetricKey(size: .bits256)))
        let (url, summary) = try await services.export.makeArchive(now: now)
        #expect(summary.notes == 1)
        let zip = try ZipReader(url: url)
        #expect(zip.names.contains("Notes/Publique.md"))
        #expect(!zip.names.contains { $0.contains("Privée") })
    }

    @Test("Un doublon ou une copie en conflit d'une note verrouillée garde son contenu chiffré")
    func copyKeepsEnvelope() async throws {
        let services = try AppServices.inMemory()
        let key = SymmetricKey(size: .bits256)
        let sealed = try secretNote().sealed(with: key)
        try await services.notes.save(sealed)

        let copy = try #require(try await services.notes.duplicate(id: sealed.id))
        #expect(copy.id != sealed.id)
        #expect(copy.isLocked)
        #expect(try copy.opened(with: key).plainText == secret)

        let conflict = try await services.database.writer.write {
            try NoteRepository.insertConflictCopy(of: sealed, attachments: services.attachments, in: $0)
        }
        #expect(try conflict.opened(with: key).plainText == secret)
    }
}
