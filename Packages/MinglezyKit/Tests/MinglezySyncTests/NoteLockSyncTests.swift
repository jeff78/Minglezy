import CryptoKit
import Foundation
import GRDB
import Testing

@testable import MinglezyCore
@testable import MinglezySync

/// Le mot de passe des notes verrouillées sur plusieurs appareils (décision D97).
@Suite("Mot de passe des notes entre appareils")
struct NoteLockSyncTests {
    private let secret = "Code du coffre 4821"

    /// Une note verrouillée avec la clé de l'appareil, enregistrée sur lui.
    private func lockedNote(on device: FakeDevice, title: String) async throws -> Note {
        let key = try #require(device.services.noteLock.key)
        var note = Note(title: title)
        note.setBlocks([NoteBlock(text: secret)])
        let sealed = try note.sealed(with: key)
        try await device.services.notes.save(sealed)
        return sealed
    }

    private func ringText(_ device: FakeDevice) async throws -> String? {
        try await device.database.reader.read { try String.fetchOne($0, sql: "SELECT keys FROM noteLock") }
    }

    @Test("Un deuxième appareil ouvre une note verrouillée sur le premier avec le même mot de passe")
    func secondDeviceOpensTheNote() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let tablet = try FakeDevice("iPad")
        try await phone.services.noteLock.createPassword("mot de passe commun")
        let note = try await lockedNote(on: phone, title: "Coffre")
        try await phone.sync(with: cloud)

        try await tablet.sync(with: cloud)
        #expect(try await tablet.services.noteLock.hasPassword())
        let received = try #require(try await tablet.note(note.id))
        #expect(received.isLocked)
        #expect(received.plainText.isEmpty)

        await #expect(throws: NoteLockService.Failure.wrongPassword) {
            try await tablet.services.noteLock.unlock(password: "autre mot de passe")
        }
        try await tablet.services.noteLock.unlock(password: "mot de passe commun")
        let key = try #require(tablet.services.noteLock.key(opening: received))
        #expect(try received.opened(with: key).plainText == secret)
    }

    @Test("Le serveur ne reçoit que la clé chiffrée par le mot de passe")
    func serverSeesOnlyWrappedKey() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice()
        try await phone.services.noteLock.createPassword("mot de passe commun")
        let noteKey = try #require(phone.services.noteLock.key).withUnsafeBytes { Data($0) }
        try await phone.sync(with: cloud)

        let fields = try #require(cloud.fields(of: RecordKey(.noteLock, NoteLockRecord.singletonId)))
        let text = try #require(fields.text("keys"))
        #expect(!text.contains("mot de passe commun"))
        #expect(!text.contains(noteKey.base64EncodedString()))
        #expect(SyncKind.noteLock.encryptedFields == ["keys"])
    }

    @Test("Changer le mot de passe sur un appareil le change sur l'autre, sans rouvrir les notes")
    func changeReachesTheOtherDevice() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let tablet = try FakeDevice("iPad")
        try await phone.services.noteLock.createPassword("premier mot de passe")
        let note = try await lockedNote(on: phone, title: "Coffre")
        try await phone.sync(with: cloud)
        try await tablet.sync(with: cloud)

        try await phone.services.noteLock.changePassword(current: "premier mot de passe", to: "second mot de passe")
        try await phone.sync(with: cloud)
        try await tablet.sync(with: cloud)

        await #expect(throws: NoteLockService.Failure.wrongPassword) {
            try await tablet.services.noteLock.unlock(password: "premier mot de passe")
        }
        try await tablet.services.noteLock.unlock(password: "second mot de passe")
        let received = try #require(try await tablet.note(note.id))
        #expect(tablet.services.noteLock.key(opening: received) != nil)
        #expect(try await ringText(phone) == (try await ringText(tablet)))
    }

    @Test("Deux appareils qui créent chacun un mot de passe avant de se parler gardent les deux, sans rien perdre")
    func independentPasswordsAreBothKept() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let tablet = try FakeDevice("iPad")
        try await phone.services.noteLock.createPassword("mot de passe du téléphone")
        try await tablet.services.noteLock.createPassword("mot de passe de la tablette")
        let phoneNote = try await lockedNote(on: phone, title: "Du téléphone")
        let tabletNote = try await lockedNote(on: tablet, title: "De la tablette")

        try await phone.sync(with: cloud, rounds: 2)
        try await tablet.sync(with: cloud, rounds: 2)
        try await phone.sync(with: cloud, rounds: 2)

        let phoneRing = try await ringText(phone)
        #expect(phoneRing == (try await ringText(tablet)))
        #expect(NoteKeyRing(text: phoneRing).keys.count == 2)
        #expect(try await phone.pending().isEmpty)
        #expect(try await tablet.pending().isEmpty)

        // Chaque mot de passe ouvre ses notes, sur les deux appareils.
        for device in [phone, tablet] {
            device.services.noteLock.lock()
            try await device.services.noteLock.unlock(password: "mot de passe du téléphone")
            let fromPhone = try #require(try await device.note(phoneNote.id))
            let fromTablet = try #require(try await device.note(tabletNote.id))
            #expect(device.services.noteLock.key(opening: fromPhone) != nil)
            #expect(device.services.noteLock.key(opening: fromTablet) == nil)

            device.services.noteLock.lock()
            try await device.services.noteLock.unlock(password: "mot de passe de la tablette")
            #expect(device.services.noteLock.key(opening: fromTablet) != nil)
            #expect(device.services.noteLock.key(opening: fromPhone) == nil)
        }
    }

    @Test("Un mot de passe réinitialisé garde l'ancien pour les anciennes notes, sur tous les appareils")
    func resetKeepsOldNotesOpenable() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let tablet = try FakeDevice("iPad")
        try await phone.services.noteLock.createPassword("premier mot de passe")
        let oldNote = try await lockedNote(on: phone, title: "Ancienne")
        phone.services.noteLock.lock()
        try await phone.sync(with: cloud)
        try await tablet.sync(with: cloud)

        try await tablet.services.noteLock.resetPassword(to: "second mot de passe")
        try await tablet.sync(with: cloud, rounds: 2)
        try await phone.sync(with: cloud, rounds: 2)

        let ring = try await ringText(phone)
        #expect(NoteKeyRing(text: ring).keys.count == 2)
        try await phone.services.noteLock.unlock(password: "premier mot de passe")
        let received = try #require(try await phone.note(oldNote.id))
        #expect(phone.services.noteLock.key(opening: received) != nil)
    }

    @Test("Le trousseau ne devient pas un élément à envoyer en boucle")
    func noEndlessResend() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice()
        let tablet = try FakeDevice()
        try await phone.services.noteLock.createPassword("mot de passe commun")
        try await phone.sync(with: cloud)
        try await tablet.sync(with: cloud)
        try await tablet.sync(with: cloud)
        #expect(try await tablet.pending().isEmpty)
        #expect(try await phone.pending().isEmpty)
    }

    @Test("Le trousseau fait l'aller-retour avec CloudKit sans perte")
    func cloudKitRoundTrip() throws {
        let ring = NoteKeyRing(keys: [
            WrappedNoteKey(keyId: UUID(), salt: Data("sel".utf8), iterations: 1_000, wrapped: Data("clé".utf8), createdAt: 1, updatedAt: 2)
        ])
        let record = SyncRecord(
            key: RecordKey(.noteLock, NoteLockRecord.singletonId),
            fields: SyncCodec.fields(of: NoteLockRecord(ring: ring, now: moment(5)))
        )
        let back = try #require(CloudKitMapping.syncRecord(from: CloudKitMapping.record(from: record)))
        #expect(back.fields == record.fields)
        #expect(NoteKeyRing(text: back.fields.text("keys")) == ring)
    }

    @Test("Les fichiers d'une note verrouillée voyagent chiffrés et s'ouvrent sur l'autre appareil avec le mot de passe (D129)")
    func lockedFilesTravelSealed() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let tablet = try FakeDevice("iPad")
        try await phone.services.noteLock.createPassword("mot de passe commun")
        let key = try #require(phone.services.noteLock.key)
        let clear = Data("Relevé 4821".utf8)
        let source = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).pdf")
        try clear.write(to: source)

        var note = Note(title: "Banque")
        let pdf = try #require(try await phone.services.notes.addAttachment(fileAt: source, noteId: note.id))
        note.setBlocks([NoteBlock(text: secret), pdf.block])
        try await phone.services.notes.save(note)
        try await phone.sync(with: cloud)
        // Avant le verrou, le fichier est parti en clair.
        #expect(cloud.asset(of: RecordKey(.attachment, pdf.id)) == clear)

        try await phone.services.notes.save(try note.sealed(with: key))
        try await phone.services.notes.protectAttachments(ofNote: note.id, with: key)
        try await phone.sync(with: cloud)
        let sent = try #require(cloud.asset(of: RecordKey(.attachment, pdf.id)))
        #expect(AttachmentCipher.isSealed(header: sent))
        #expect(sent.range(of: Data("4821".utf8)) == nil)

        try await tablet.sync(with: cloud)
        #expect(tablet.attachments.isSealed(id: pdf.id))
        #expect(tablet.attachments.data(for: pdf.id) == nil)
        try await tablet.services.noteLock.unlock(password: "mot de passe commun")
        #expect(tablet.attachments.data(for: pdf.id) == clear)
        tablet.services.noteLock.lock()
        #expect(tablet.attachments.data(for: pdf.id) == nil)
    }
}
