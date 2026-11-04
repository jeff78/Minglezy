import Foundation
import GRDB
import Testing

@testable import MinglezyCore
@testable import MinglezySync

/// Les notes ne perdent jamais de contenu, même modifiées hors ligne sur deux appareils.
@Suite("Synchronisation des notes")
struct NoteConflictScenarioTests {
    // MARK: - Notes : ne jamais perdre de contenu

    @Test("Une note modifiée sur un seul appareil est simplement mise à jour")
    func noteEditedOnOneDevice() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Courses", "Pain")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        var edited = try #require(try await deviceB.note(note.id))
        edited.setBlocks(content("Pain et lait"))
        edited.updatedAt = .now.addingTimeInterval(5)
        try await deviceB.services.notes.save(edited)
        try await deviceB.sync(with: cloud)
        try await deviceA.sync(with: cloud)

        #expect(try await deviceA.note(note.id)?.plainText == "Pain et lait")
        #expect(try await deviceA.allNotes().count == 1)
    }

    @Test("Une note modifiée hors ligne sur deux appareils garde les deux versions")
    func conflictKeepsBothVersions() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Courses", "Pain")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        var onA = try #require(try await deviceA.note(note.id))
        onA.setBlocks(content("Pain et beurre"))
        onA.updatedAt = .now.addingTimeInterval(5)
        try await deviceA.services.notes.save(onA)
        var onB = try #require(try await deviceB.note(note.id))
        onB.setBlocks(content("Pain et lait"))
        onB.updatedAt = .now.addingTimeInterval(10)
        try await deviceB.services.notes.save(onB)

        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud, rounds: 2)
        try await deviceA.sync(with: cloud, rounds: 2)
        try await deviceB.sync(with: cloud)

        for device in [deviceA, deviceB] {
            let notes = try await device.allNotes()
            #expect(notes.count == 2, "\(device.name) doit avoir les deux versions")
            let texts = Set(notes.map(\.plainText))
            #expect(texts == ["Pain et beurre", "Pain et lait"])
            #expect(notes.contains { $0.title == "Courses (copie en conflit)" })
            #expect(try await device.pending().isEmpty)
        }
    }

    @Test("La copie en conflit d'une note sans titre s'appelle « Note (copie en conflit) »")
    func untitledConflictCopy() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("", "Pain")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        var onA = try #require(try await deviceA.note(note.id))
        onA.setBlocks(content("Pain A"))
        try await deviceA.services.notes.save(onA)
        var onB = try #require(try await deviceB.note(note.id))
        onB.setBlocks(content("Pain B"))
        try await deviceB.services.notes.save(onB)

        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        #expect(try await deviceB.allNotes().contains { $0.title == "Note (copie en conflit)" })
    }

    @Test("La copie en conflit emporte ses propres images")
    func conflictCopyDuplicatesImages() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Photo", "Début")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        var onA = try #require(try await deviceA.note(note.id))
        onA.setBlocks(content("Version A"))
        try await deviceA.services.notes.save(onA)

        // B ajoute une image à sa version.
        let imageId = try #require(try await deviceB.services.notes.addImage(sampleJPEG(), noteId: note.id))
        var onB = try #require(try await deviceB.note(note.id))
        onB.setBlocks(content("Version B") + [NoteBlock(kind: .image, attachmentId: imageId)])
        try await deviceB.services.notes.save(onB)

        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        let copy = try #require(try await deviceB.allNotes().first { $0.title == "Photo (copie en conflit)" })
        let copiedImage = try #require(copy.blockList.first { $0.kind == .image }?.attachmentId)
        #expect(copiedImage != imageId)
        #expect(deviceB.attachments.data(for: copiedImage) == deviceB.attachments.data(for: imageId))
        let owner = try await deviceB.database.reader.read { db in try Attachment.fetchOne(db, key: copiedImage)?.noteId }
        #expect(owner == copy.id)
    }

    @Test("Une note mise à la corbeille ici et modifiée ailleurs reste récupérable avec le nouveau texte")
    func trashedHereEditedThere() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Courses", "Pain")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        try await deviceA.services.notes.trash(id: note.id, now: moment(100))
        var onB = try #require(try await deviceB.note(note.id))
        onB.setBlocks(content("Pain et lait"))
        onB.updatedAt = moment(200)
        try await deviceB.services.notes.save(onB)

        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud, rounds: 2)
        try await deviceA.sync(with: cloud)

        for device in [deviceA, deviceB] {
            let merged = try #require(try await device.note(note.id))
            #expect(merged.deletedAt != nil)
            #expect(merged.plainText == "Pain et lait")
            #expect(try await device.allNotes().count == 1)
        }
    }
}
