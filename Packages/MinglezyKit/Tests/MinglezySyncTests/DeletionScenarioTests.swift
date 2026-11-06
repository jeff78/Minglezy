import Foundation
import GRDB
import Testing

@testable import MinglezyCore
@testable import MinglezySync

/// Suppressions, changement de compte iCloud et convergence de deux appareils.
@Suite("Synchronisation des suppressions et des comptes")
struct DeletionScenarioTests {
    // MARK: - Suppressions

    @Test("La corbeille se propage, puis la purge supprime pour de bon partout")
    func trashThenPurge() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Vieux", "Brouillon")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        try await deviceA.services.notes.trash(id: note.id)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)
        #expect(try await deviceB.note(note.id)?.deletedAt != nil)

        try await deviceA.services.trash.purgeExpired(now: .now.addingTimeInterval(31 * 86_400))
        try await deviceA.sync(with: cloud)
        #expect(cloud.recordCount == 0)
        try await deviceB.sync(with: cloud)

        #expect(try await deviceB.note(note.id) == nil)
        #expect(try await deviceB.pending().isEmpty)
    }

    @Test("Supprimer pour de bon depuis la corbeille efface partout une note, une tâche et un dossier choisis")
    func permanentDeletionFromTheTrashPropagates() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Note", "Brouillon")
        let task = TaskItem(title: "Tâche")
        let folder = Space(name: "Dossier")
        let spared = TaskItem(title: "Gardée à la corbeille")
        try await deviceA.services.notes.save(note)
        try await deviceA.services.tasks.save(task)
        try await deviceA.services.tasks.save(spared)
        try await deviceA.services.spaces.save(folder)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        try await deviceA.services.notes.trash(id: note.id)
        try await deviceA.services.tasks.trash(id: task.id)
        try await deviceA.services.tasks.trash(id: spared.id)
        try await deviceA.services.spaces.trash(id: folder.id)
        try await deviceA.services.trash.deletePermanently(
            TrashSelection(noteIds: [note.id], taskIds: [task.id], spaceIds: [folder.id])
        )
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        #expect(try await deviceB.note(note.id) == nil)
        #expect(try await deviceB.task(task.id) == nil)
        #expect(try await deviceB.services.spaces.space(id: folder.id) == nil)
        #expect(try await deviceB.task(spared.id)?.deletedAt != nil, "Ce qui n'était pas choisi reste à la corbeille")
        #expect(cloud.recordCount == 1)
        #expect(try await deviceA.pending().isEmpty)
    }

    @Test("Une image purgée est supprimée partout, fichier compris")
    func purgedImageDisappears() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Photo", "Légende")
        try await deviceA.services.notes.save(note)
        let imageId = try #require(try await deviceA.services.notes.addImage(sampleJPEG(), noteId: note.id))
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)
        #expect(deviceB.attachments.data(for: imageId) != nil)

        try await deviceA.services.notes.trash(id: note.id)
        try await deviceA.services.trash.purgeExpired(now: .now.addingTimeInterval(31 * 86_400))
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        #expect(cloud.recordCount == 0)
        let attachmentsOnB = try await deviceB.database.reader.read { db in try Attachment.fetchCount(db) }
        #expect(attachmentsOnB == 0)
        #expect(deviceB.attachments.data(for: imageId) == nil)
    }

    @Test("Un élément supprimé sur le serveur mais modifié ici est conservé et renvoyé")
    func remoteDeletionDoesNotEraseLocalEdit() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Idée", "Première version")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        try await deviceA.services.notes.trash(id: note.id)
        try await deviceA.services.trash.purgeExpired(now: .now.addingTimeInterval(31 * 86_400))
        try await deviceA.sync(with: cloud)

        var onB = try #require(try await deviceB.note(note.id))
        onB.setBlocks(content("Version retravaillée"))
        onB.updatedAt = .now.addingTimeInterval(5)
        try await deviceB.services.notes.save(onB)

        // La suppression arrive avant l'envoi : la modification locale gagne.
        try await deviceB.store.apply(saves: [], deletions: [RecordKey(.note, note.id)])
        #expect(try await deviceB.note(note.id)?.plainText == "Version retravaillée")

        try await deviceB.sync(with: cloud, rounds: 2)
        #expect(cloud.fields(of: RecordKey(.note, note.id)) != nil)
        #expect(try await deviceB.pending().isEmpty)
    }

    @Test("Envoyer un élément que le serveur a perdu le recrée")
    func missingOnServerIsRecreated() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let note = makeNote("Idée", "Texte")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        try await deviceA.services.notes.trash(id: note.id)
        try await deviceA.services.trash.purgeExpired(now: .now.addingTimeInterval(31 * 86_400))
        try await deviceA.sync(with: cloud)

        var onB = try #require(try await deviceB.note(note.id))
        onB.setBlocks(content("Texte modifié"))
        onB.updatedAt = .now.addingTimeInterval(5)
        try await deviceB.services.notes.save(onB)
        try await deviceB.sync(with: cloud, rounds: 2)

        #expect(cloud.fields(of: RecordKey(.note, note.id)) != nil)
        try await deviceA.sync(with: cloud)
        #expect(try await deviceA.note(note.id)?.plainText == "Texte modifié")
    }

    // MARK: - Compte iCloud

    @Test("Après un changement de compte, tout est renvoyé vers le nouveau compte")
    func accountSwitchUploadsEverything() async throws {
        let oldCloud = FakeCloud()
        let newCloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        try await phone.services.notes.save(makeNote("Idée", "Texte"))
        try await phone.services.tasks.save(TaskItem(title: "Appeler"))
        let note = try #require(try await phone.allNotes().first)
        let imageId = try #require(try await phone.services.notes.addImage(sampleJPEG(), noteId: note.id))
        try await phone.sync(with: oldCloud)
        #expect(oldCloud.recordCount == 3)

        try await phone.switchAccount()
        try await phone.sync(with: newCloud)

        #expect(newCloud.recordCount == 3)
        #expect(try await phone.pending().isEmpty)
        #expect(try await phone.allNotes().count == 1, "Les données locales sont conservées")
        #expect(phone.attachments.data(for: imageId) != nil)
    }

    @Test("Retrouver un compte déjà synchronisé ne duplique rien")
    func reconnectingSameAccountDoesNotDuplicate() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        try await phone.services.notes.save(makeNote("Idée", "Texte"))
        try await phone.sync(with: cloud)

        try await phone.switchAccount()
        try await phone.sync(with: cloud, rounds: 2)

        #expect(try await phone.allNotes().count == 1)
        #expect(cloud.recordCount == 1)
        #expect(try await phone.pending().isEmpty)
    }

    // MARK: - Convergence

    @Test("Deux appareils qui créent chacun de leur côté se retrouvent avec les deux")
    func independentCreations() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        try await deviceA.services.notes.save(makeNote("De A", "Texte A"))
        try await deviceB.services.notes.save(makeNote("De B", "Texte B"))

        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)
        try await deviceA.sync(with: cloud)

        #expect(try await deviceA.allNotes().count == 2)
        #expect(try await deviceB.allNotes().count == 2)
    }

    @Test("Un rangement déplace la note partout")
    func moveAcrossDevices() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let space = Space(name: "Maison")
        try await deviceA.services.spaces.save(space)
        let note = makeNote("Idée", "Texte")
        try await deviceA.services.notes.save(note)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        try await deviceB.services.notes.move(id: note.id, to: space.id)
        try await deviceB.sync(with: cloud)
        try await deviceA.sync(with: cloud)

        #expect(try await deviceA.note(note.id)?.spaceId == space.id)
    }
}
