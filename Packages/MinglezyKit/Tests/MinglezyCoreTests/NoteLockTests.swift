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
        let noteKey = try #require(service.key).withUnsafeBytes { Data($0) }
        let stored = try #require(try await database.reader.read { try String.fetchOne($0, sql: "SELECT keys FROM noteLock") })
        let entry = try #require(NoteKeyRing(text: stored).keys.first)
        #expect(entry.wrapped.range(of: noteKey) == nil)
        #expect(!stored.contains("un mot de passe"))
        #expect(!stored.contains(noteKey.base64EncodedString()))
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

@Suite("Trousseau de clés")
struct NoteKeyRingTests {
    private func entry(_ id: UUID = UUID(), updated: Int64 = 1, wrapped: String = "a", created: Int64 = 1) -> WrappedNoteKey {
        WrappedNoteKey(
            keyId: id,
            salt: Data("sel".utf8),
            iterations: 1_000,
            wrapped: Data(wrapped.utf8),
            createdAt: created,
            updatedAt: updated
        )
    }

    @Test("Le texte se relit à l'identique, quel que soit l'ordre des clés")
    func textRoundTrip() {
        let first = entry(), second = entry()
        let ring = NoteKeyRing(keys: [first, second])
        #expect(NoteKeyRing(text: ring.text) == NoteKeyRing(keys: ring.keys.sorted { $0.keyId.uuidString < $1.keyId.uuidString }))
        #expect(NoteKeyRing(keys: [second, first]).text == ring.text)
    }

    @Test("Un texte illisible donne un trousseau vide")
    func unreadable() {
        #expect(NoteKeyRing(text: "pas du JSON").isEmpty)
        #expect(NoteKeyRing(text: nil).isEmpty)
    }

    @Test("Fusionner garde toutes les clés")
    func mergeKeepsEveryKey() {
        let mine = entry(), theirs = entry()
        let merged = NoteKeyRing.merged(NoteKeyRing(keys: [mine]), NoteKeyRing(keys: [theirs]))
        #expect(Set(merged.keys.map(\.keyId)) == [mine.keyId, theirs.keyId])
    }

    @Test("Pour une même clé, le mot de passe changé en dernier gagne")
    func newestPasswordWins() {
        let id = UUID()
        let old = entry(id, updated: 1, wrapped: "ancien")
        let new = entry(id, updated: 2, wrapped: "nouveau")
        #expect(NoteKeyRing.merged(NoteKeyRing(keys: [old]), NoteKeyRing(keys: [new])).keys == [new])
        #expect(NoteKeyRing.merged(NoteKeyRing(keys: [new]), NoteKeyRing(keys: [old])).keys == [new])
    }

    @Test("La fusion donne le même résultat dans les deux sens, même à égalité")
    func mergeIsCommutative() {
        let id = UUID()
        let one = NoteKeyRing(keys: [entry(id, updated: 5, wrapped: "x"), entry()])
        let two = NoteKeyRing(keys: [entry(id, updated: 5, wrapped: "y")])
        #expect(NoteKeyRing.merged(one, two).text == NoteKeyRing.merged(two, one).text)
    }
}

@Suite("Changer ou réinitialiser le mot de passe")
struct NoteLockPasswordChangeTests {
    private func makeService() throws -> (NoteLockService, AppDatabase) {
        let database = try AppDatabase.inMemory()
        return (NoteLockService(database: database, iterations: 1_000), database)
    }

    private func sealedNote(with key: SymmetricKey) throws -> Note {
        try secretNote().sealed(with: key)
    }

    @Test("Après un changement, l'ancien mot de passe ne marche plus et le nouveau ouvre les mêmes notes")
    func changeKeepsNotesReadable() async throws {
        let (service, database) = try makeService()
        try await service.createPassword("premier mot de passe")
        let note = try sealedNote(with: #require(service.key))

        service.lock()
        try await service.changePassword(current: "premier mot de passe", to: "second mot de passe")
        #expect(!service.isUnlocked)
        let fresh = NoteLockService(database: database, iterations: 1_000)
        await #expect(throws: NoteLockService.Failure.wrongPassword) { try await fresh.unlock(password: "premier mot de passe") }
        try await fresh.unlock(password: "second mot de passe")
        #expect(fresh.key(opening: note) != nil)
    }

    @Test("Le même mot de passe est refusé, et rien ne change")
    func samePasswordIsRefused() async throws {
        let (service, database) = try makeService()
        try await service.createPassword("premier mot de passe")
        let before = try await database.reader.read { try String.fetchOne($0, sql: "SELECT keys FROM noteLock") }

        await #expect(throws: NoteLockService.Failure.samePassword) {
            try await service.changePassword(current: "premier mot de passe", to: "premier mot de passe")
        }
        let after = try await database.reader.read { try String.fetchOne($0, sql: "SELECT keys FROM noteLock") }
        #expect(before == after)
    }

    @Test("Deux saisies équivalentes en Unicode sont le même mot de passe")
    func unicodeEquivalentIsTheSamePassword() async throws {
        let (service, _) = try makeService()
        try await service.createPassword("l\u{E9}gumes du jardin")
        await #expect(throws: NoteLockService.Failure.samePassword) {
            try await service.changePassword(current: "l\u{E9}gumes du jardin", to: "le\u{301}gumes du jardin")
        }
    }

    @Test("Un mauvais mot de passe actuel est signalé avant le même mot de passe")
    func wrongCurrentComesFirst() async throws {
        let (service, _) = try makeService()
        try await service.createPassword("premier mot de passe")
        await #expect(throws: NoteLockService.Failure.wrongPassword) {
            try await service.changePassword(current: "mauvais mot de passe", to: "mauvais mot de passe")
        }
    }

    @Test("Changer le mot de passe demande l'actuel, et un nouveau assez long")
    func changeNeedsCurrent() async throws {
        let (service, _) = try makeService()
        try await service.createPassword("premier mot de passe")
        await #expect(throws: NoteLockService.Failure.wrongPassword) {
            try await service.changePassword(current: "mauvais mot de passe", to: "second mot de passe")
        }
        await #expect(throws: NoteLockService.Failure.tooShort) {
            try await service.changePassword(current: "premier mot de passe", to: "court")
        }
        try await service.unlock(password: "premier mot de passe")
    }

    @Test("Après une réinitialisation, l'ancien mot de passe ouvre les anciennes notes et le nouveau les récentes")
    func resetKeepsOldKey() async throws {
        let (service, database) = try makeService()
        try await service.createPassword("premier mot de passe")
        let oldNote = try sealedNote(with: #require(service.key))
        service.lock()

        try await service.resetPassword(to: "second mot de passe")
        // Une réinitialisation n'ouvre pas les notes : il faut saisir le nouveau mot de passe.
        #expect(!service.isUnlocked)
        try await service.unlock(password: "second mot de passe")
        let newNote = try sealedNote(with: #require(service.key))
        service.lock()

        let withNew = NoteLockService(database: database, iterations: 1_000)
        try await withNew.unlock(password: "second mot de passe")
        #expect(withNew.key(opening: newNote) != nil)
        #expect(withNew.key(opening: oldNote) == nil)

        let withOld = NoteLockService(database: database, iterations: 1_000)
        try await withOld.unlock(password: "premier mot de passe")
        #expect(withOld.key(opening: oldNote) != nil)
        #expect(withOld.key(opening: newNote) == nil)
    }

    @Test("Une nouvelle note se verrouille avec la clé la plus récente")
    func newestKeyLocksNewNotes() async throws {
        let (service, _) = try makeService()
        try await service.createPassword("premier mot de passe")
        let oldKey = try #require(service.key)
        service.lock()
        try await service.resetPassword(to: "second mot de passe")
        try await service.unlock(password: "second mot de passe")
        let newKey = try #require(service.key)
        #expect(newKey != oldKey)
        // Les deux mots de passe donnent les deux clés, et la plus récente verrouille.
        try await service.unlock(password: "premier mot de passe")
        #expect(service.key == newKey)
    }

    @Test("Le trousseau est mis en file pour iCloud")
    func queuedForSync() async throws {
        let (service, database) = try makeService()
        try await service.createPassword("premier mot de passe")
        let kinds = try await database.reader.read { try String.fetchAll($0, sql: "SELECT kind FROM syncPending") }
        #expect(kinds == ["noteLock"])
    }

    @Test("Le mot de passe créé avant la migration du trousseau est repris")
    func migrationKeepsExistingPassword() async throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        try AppDatabase.migrator.migrate(queue, upTo: "v11-mot-de-passe-des-notes")
        let noteKey = SymmetricKey(size: .bits256)
        let salt = Data("0123456789abcdef".utf8)
        let wrapper = try NoteLockService.derive("ancien mot de passe", salt: salt, iterations: 1_000)
        let wrapped = try AES.GCM.seal(
            noteKey.withUnsafeBytes { Data($0) },
            using: wrapper,
            authenticating: Data("minglezy.lockkey.v1".utf8)
        ).combined
        try await queue.write { db in
            try db.execute(
                sql: "INSERT INTO noteLock (id, salt, iterations, wrappedKey, createdAt) VALUES (1, ?, 1000, ?, ?)",
                arguments: [salt, wrapped, now]
            )
        }
        let database = try AppDatabase(queue)
        let service = NoteLockService(database: database, iterations: 1_000)
        #expect(try await service.hasPassword())
        try await service.unlock(password: "ancien mot de passe")
        let note = try secretNote().sealed(with: noteKey)
        #expect(service.key(opening: note) != nil)
    }
}

@Suite("Face ID et Touch ID")
struct NoteLockBiometricsTests {
    private func makeService(_ biometrics: ManualBiometrics, database: AppDatabase? = nil) throws -> (NoteLockService, AppDatabase) {
        let database = try database ?? AppDatabase.inMemory()
        return (NoteLockService(database: database, iterations: 1_000, biometrics: biometrics), database)
    }

    @Test("Sans biométrie, rien n'est proposé")
    func noBiometrics() throws {
        let service = NoteLockService(database: try AppDatabase.inMemory(), iterations: 1_000)
        #expect(service.biometryKind == .none)
        #expect(!service.isBiometricUnlockEnabled)
    }

    @Test("Il faut avoir déverrouillé les notes pour allumer la biométrie")
    func enableNeedsUnlock() async throws {
        let (service, _) = try makeService(ManualBiometrics())
        try await service.createPassword("un mot de passe")
        service.lock()
        #expect(throws: NoteLockService.Failure.locked) { try service.enableBiometricUnlock() }
        #expect(!service.isBiometricUnlockEnabled)
    }

    @Test("Un appareil sans biométrie refuse de l'allumer")
    func enableNeedsHardware() async throws {
        let (service, _) = try makeService(ManualBiometrics(kind: .none))
        try await service.createPassword("un mot de passe")
        #expect(throws: BiometricFailure.unavailable) { try service.enableBiometricUnlock() }
        #expect(!service.isBiometricUnlockEnabled)
    }

    @Test("Après un nouveau lancement, la biométrie ouvre les notes sans mot de passe")
    func opensWithoutPassword() async throws {
        let biometrics = ManualBiometrics()
        let (first, database) = try makeService(biometrics)
        try await first.createPassword("un mot de passe")
        let note = try secretNote().sealed(with: #require(first.key))
        try first.enableBiometricUnlock()
        #expect(first.isBiometricUnlockEnabled)

        let (relaunched, _) = try makeService(biometrics, database: database)
        #expect(!relaunched.isUnlocked)
        try await relaunched.unlockWithBiometrics(reason: "Test")
        #expect(relaunched.key(opening: note) != nil)
    }

    @Test("Annuler garde les notes fermées, et la biométrie reste allumée")
    func cancelledKeepsLocked() async throws {
        let biometrics = ManualBiometrics()
        let (service, _) = try makeService(biometrics)
        try await service.createPassword("un mot de passe")
        try service.enableBiometricUnlock()
        service.lock()

        biometrics.failure = .cancelled
        await #expect(throws: BiometricFailure.cancelled) { try await service.unlockWithBiometrics(reason: "Test") }
        #expect(!service.isUnlocked)
        #expect(service.isBiometricUnlockEnabled)
    }

    @Test("Des clés qui ne sont plus dans le trousseau n'ouvrent rien, et sont effacées")
    func staleKeysAreDropped() async throws {
        let biometrics = ManualBiometrics()
        let (service, _) = try makeService(biometrics)
        try await service.createPassword("un mot de passe")
        service.lock()
        try biometrics.save([StoredNoteKey(keyId: UUID(), key: Data(repeating: 7, count: 32))])

        await #expect(throws: BiometricFailure.invalidated) { try await service.unlockWithBiometrics(reason: "Test") }
        #expect(!service.isUnlocked)
        #expect(!service.isBiometricUnlockEnabled)
    }

    @Test("Une biométrie qui a changé ramène au mot de passe")
    func invalidatedFallsBack() async throws {
        let biometrics = ManualBiometrics()
        let (service, _) = try makeService(biometrics)
        try await service.createPassword("un mot de passe")
        try service.enableBiometricUnlock()
        service.lock()
        biometrics.failure = .invalidated
        await #expect(throws: BiometricFailure.invalidated) { try await service.unlockWithBiometrics(reason: "Test") }
        biometrics.failure = nil
        try await service.unlock(password: "un mot de passe")
        #expect(service.isUnlocked)
    }

    @Test("Taper le mot de passe ajoute à la biométrie les clés qu'elle n'avait pas")
    func passwordRefreshesStoredKeys() async throws {
        let biometrics = ManualBiometrics()
        let (service, database) = try makeService(biometrics)
        try await service.createPassword("premier mot de passe")
        try service.enableBiometricUnlock()
        #expect(biometrics.storedKeys?.count == 1)

        // Une deuxième clé arrive (créée sur un autre appareil), avec son mot de passe.
        let other = NoteLockService(database: database, iterations: 1_000)
        try await other.resetPassword(to: "second mot de passe")

        try await service.unlock(password: "second mot de passe")
        #expect(biometrics.storedKeys?.count == 2)
    }

    @Test("Réinitialiser le mot de passe éteint la biométrie, et l'éteindre efface les clés")
    func resetAndDisable() async throws {
        let biometrics = ManualBiometrics()
        let (service, _) = try makeService(biometrics)
        try await service.createPassword("premier mot de passe")
        try service.enableBiometricUnlock()
        try await service.resetPassword(to: "second mot de passe")
        #expect(!service.isBiometricUnlockEnabled)
        #expect(biometrics.storedKeys == nil)

        try await service.unlock(password: "second mot de passe")
        try service.enableBiometricUnlock()
        service.disableBiometricUnlock()
        #expect(biometrics.storedKeys == nil)
    }

    @Test("Changer le mot de passe garde la biométrie : les clés sont les mêmes")
    func changeKeepsBiometrics() async throws {
        let biometrics = ManualBiometrics()
        let (service, database) = try makeService(biometrics)
        try await service.createPassword("premier mot de passe")
        let note = try secretNote().sealed(with: #require(service.key))
        try service.enableBiometricUnlock()
        try await service.changePassword(current: "premier mot de passe", to: "second mot de passe")
        service.lock()

        let (relaunched, _) = try makeService(biometrics, database: database)
        try await relaunched.unlockWithBiometrics(reason: "Test")
        #expect(relaunched.key(opening: note) != nil)
    }
}
