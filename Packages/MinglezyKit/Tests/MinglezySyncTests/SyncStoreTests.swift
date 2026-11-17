import Foundation
import GRDB
import Testing

@testable import MinglezyCore
@testable import MinglezySync

@Suite("File d'envoi et accusés de réception")
struct SyncStoreTests {
    @Test("Chaque écriture locale laisse une trace dans la file")
    func writesAreQueued() async throws {
        let device = try FakeDevice()
        let note = Note(title: "Idée", blocks: #"[{"kind":"paragraph","text":"x"}]"#, plainText: "x")
        let task = TaskItem(title: "Appeler")
        let space = Space(name: "Maison")
        try await device.services.notes.save(note)
        try await device.services.tasks.save(task)
        try await device.services.spaces.save(space)

        let pending = Set(try await device.pending())
        #expect(
            pending == [
                PendingChange(key: RecordKey(.note, note.id), operation: .save),
                PendingChange(key: RecordKey(.task, task.id), operation: .save),
                PendingChange(key: RecordKey(.space, space.id), operation: .save),
            ]
        )
    }

    @Test("On sait si le serveur a déjà eu un élément, pour ne pas recréer une zone effacée ailleurs")
    func knowsWhatTheServerHad() async throws {
        let device = try FakeDevice()
        let note = Note(title: "Idée", blocks: #"[{"kind":"paragraph","text":"x"}]"#, plainText: "x")
        try await device.services.notes.save(note)
        #expect(try await device.store.hasServerRecord(id: note.id) == false)

        try await device.store.didSave([
            SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: try #require(await device.note(note.id))))
        ])
        #expect(try await device.store.hasServerRecord(id: note.id))

        // Après un changement de compte ou un effacement, on ne sait plus rien du serveur : la zone sera recréée.
        try await device.store.forgetServerState()
        #expect(try await device.store.hasServerRecord(id: note.id) == false)
    }

    @Test("Les modifications en masse (corbeille, rangement, favoris) sont aussi vues")
    func bulkUpdatesAreQueued() async throws {
        let device = try FakeDevice()
        let note = Note(title: "Idée", blocks: #"[{"kind":"paragraph","text":"x"}]"#, plainText: "x")
        try await device.services.notes.save(note)
        try await device.store.didSave([
            SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: try #require(await device.note(note.id))))
        ])
        #expect(try await device.pending().isEmpty)

        try await device.services.notes.setFavorite(true, id: note.id)
        #expect(try await device.pending() == [PendingChange(key: RecordKey(.note, note.id), operation: .save)])
    }

    @Test("Une suppression définitive remplace l'envoi par une suppression")
    func hardDeleteIsQueued() async throws {
        let device = try FakeDevice()
        let note = Note(title: "Idée", blocks: #"[{"kind":"paragraph","text":"x"}]"#, plainText: "x")
        try await device.services.notes.save(note)
        try await device.services.notes.trash(id: note.id)
        try await device.services.trash.purgeExpired(now: .now.addingTimeInterval(31 * 86_400))

        #expect(try await device.pending() == [PendingChange(key: RecordKey(.note, note.id), operation: .delete)])
    }

    @Test("L'envoi d'un élément ajoute les métadonnées du serveur")
    func outgoingCarriesSystemFields() async throws {
        let device = try FakeDevice()
        let task = TaskItem(title: "Appeler")
        try await device.services.tasks.save(task)
        let key = RecordKey(.task, task.id)

        let first = try #require(try await device.store.outgoing([key])[key])
        #expect(first.systemFields == nil)

        try await device.store.didSave([SyncRecord(key: key, fields: first.fields, systemFields: Data("7".utf8))])
        let second = try #require(try await device.store.outgoing([key])[key])
        #expect(second.systemFields == Data("7".utf8))
    }

    @Test("Un élément modifié pendant l'envoi reste dans la file")
    func editDuringSendStaysPending() async throws {
        let device = try FakeDevice()
        var task = TaskItem(title: "Appeler")
        try await device.services.tasks.save(task)
        let key = RecordKey(.task, task.id)
        let sent = try #require(try await device.store.outgoing([key])[key])

        task.title = "Appeler Paul"
        task.updatedAt = .now.addingTimeInterval(1)
        try await device.services.tasks.save(task)
        try await device.store.didSave([sent])

        #expect(try await device.pending() == [PendingChange(key: key, operation: .save)])
    }

    @Test("Appliquer des changements du serveur ne les renvoie pas")
    func applyDoesNotEcho() async throws {
        let source = try FakeDevice("A")
        let target = try FakeDevice("B")
        let cloud = FakeCloud()
        let task = TaskItem(title: "Appeler")
        try await source.services.tasks.save(task)
        try await source.sync(with: cloud)

        try await target.sync(with: cloud)
        #expect(try await target.task(task.id)?.title == "Appeler")
        #expect(try await target.pending().isEmpty)
    }

    @Test("Une image sans fichier n'est pas envoyée")
    func attachmentWithoutFileIsSkipped() async throws {
        let device = try FakeDevice()
        let note = Note(title: "Photo", blocks: #"[{"kind":"paragraph","text":"x"}]"#, plainText: "x")
        try await device.services.notes.save(note)
        let attachmentId = try #require(try await device.services.notes.addImage(sampleJPEG(), noteId: note.id))
        let key = RecordKey(.attachment, attachmentId)
        #expect(try await device.store.outgoing([key])[key]?.assetURL != nil)

        device.attachments.remove(id: attachmentId)
        #expect(try await device.store.outgoing([key])[key] == nil)
    }

    @Test("Les réglages de synchronisation se relisent")
    func metaRoundTrip() async throws {
        let device = try FakeDevice()
        #expect(try await device.store.meta("isEnabled") == nil)
        try await device.store.setMeta("isEnabled", Data("0".utf8))
        #expect(try await device.store.meta("isEnabled") == Data("0".utf8))
        try await device.store.setMeta("isEnabled", nil)
        #expect(try await device.store.meta("isEnabled") == nil)
    }
}

@Suite("Ce qu'une zone partagée peut écrire (D147)")
struct SharedZoneInputTests {
    @Test("Un élément venu d'un partage ne remplace jamais un élément à soi qui a le même numéro")
    func sharedZoneCannotOverwriteOwnItems() async throws {
        let device = try FakeDevice()
        let mine = Note(title: "À moi", blocks: #"[{"kind":"paragraph","text":"secret"}]"#, plainText: "secret")
        try await device.services.notes.save(mine)
        var forged = SyncCodec.fields(of: mine)
        forged["title"] = .text("Écrasée")

        _ = try await device.store.apply(saves: [SyncRecord(key: RecordKey(.note, mine.id), fields: forged, origin: "autre")])

        #expect(try await device.note(mine.id)?.title == "À moi")
    }

    @Test("Un partage ne peut pas envoyer de trousseau ni de dossier intelligent")
    func sharedZoneCannotSendPrivateKinds() async throws {
        let device = try FakeDevice()
        let folder = SmartFolder(name: "Injecté")
        let record = SyncRecord(key: RecordKey(.smartFolder, folder.id), fields: SyncCodec.fields(of: folder), origin: "autre")

        _ = try await device.store.apply(saves: [record])

        let count = try await device.services.database.writer.read { try SmartFolder.fetchCount($0) }
        #expect(count == 0)
    }

    @Test("La liste d'éléments d'une tâche part chiffrée")
    func checklistIsEncrypted() {
        #expect(SyncKind.task.encryptedFields.contains("checklist"))
    }

    @Test("L'heure du serveur retenue est la plus récente des dates reçues, et s'oublie (D180)")
    func serverClock() async throws {
        let device = try FakeDevice()
        let noon = Date(timeIntervalSince1970: 1_800_000_000)
        try await device.store.recordServerClock(from: [noon.addingTimeInterval(-60), noon, noon.addingTimeInterval(-3_600)])
        try await device.store.recordServerClock(from: [])
        try await device.store.recordServerClock(from: [noon.addingTimeInterval(-86_400)])
        #expect(try await device.database.reader.read { try ServerClock.lastSeen(in: $0) } == noon)

        try await device.store.forgetServerClock()
        #expect(try await device.database.reader.read { try ServerClock.lastSeen(in: $0) } == nil)
    }
}
