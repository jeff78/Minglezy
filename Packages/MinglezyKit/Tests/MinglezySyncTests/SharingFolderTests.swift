import Foundation
import GRDB
import MinglezyCore
import Testing

@testable import MinglezySync

/// Le partage d'un dossier entier entre deux comptes (décision D113, jalon 2). Alice est la propriétaire, Bob est invité.
@Suite("Partage d'un dossier")
struct SharingFolderTests {
    private struct World {
        let alice: FakeDevice
        let bob: FakeDevice
        let cloud: FakeCloud
        let folder: Space
        let sub: Space
        let note: Note
        let deepNote: Note
        let task: TaskItem
    }

    /// Alice a un dossier avec un sous-dossier, une note dans chacun et une tâche, et le partage avec Bob.
    private func setUp(role: ShareRole) async throws -> World {
        let alice = try FakeDevice("Alice")
        let bob = try FakeDevice("Bob")
        let cloud = FakeCloud(ownerName: "alice")
        let folder = Space(name: "Vacances")
        let sub = Space(name: "Réservations", parentId: folder.id)
        let note = makeNote("Programme", "Lundi, plage", spaceId: folder.id)
        let deepNote = makeNote("Hôtel", "Chambre 12", spaceId: sub.id)
        let task = TaskItem(title: "Réserver le train", spaceId: folder.id)
        try await alice.services.spaces.save(folder)
        try await alice.services.spaces.save(sub)
        try await alice.services.notes.save(note)
        try await alice.services.notes.save(deepNote)
        try await alice.services.tasks.save(task)
        try await alice.sync(with: cloud, rounds: 2)
        cloud.share(folder: folder.id, with: "bob", role: role)
        try await alice.sync(with: cloud)
        try await bob.syncShared(with: cloud, as: "bob")
        return World(alice: alice, bob: bob, cloud: cloud, folder: folder, sub: sub, note: note, deepNote: deepNote, task: task)
    }

    @Test("Bob reçoit le dossier avec ses sous-dossiers, ses notes et ses tâches, tous dans le même partage")
    func receiveFolder() async throws {
        let world = try await setUp(role: .readWrite)

        #expect(try await world.bob.space(world.folder.id)?.name == "Vacances")
        #expect(try await world.bob.space(world.sub.id)?.parentId == world.folder.id)
        #expect(try await world.bob.note(world.note.id)?.spaceId == world.folder.id)
        #expect(try await world.bob.note(world.deepNote.id)?.spaceId == world.sub.id)
        #expect(try await world.bob.task(world.task.id)?.title == "Réserver le train")

        // Un seul partage, sur le dossier. Les notes et le sous-dossier en font partie, sans ligne à eux.
        #expect(try await world.bob.services.shares.info(for: world.folder.id)?.kind == ShareInfo.spaceKind)
        #expect(try await world.bob.services.shares.info(for: world.note.id) == nil)
        for note in [world.note, world.deepNote] {
            let info = try #require(try await world.bob.services.shares.info(forNote: note.id))
            #expect(info.itemId == world.folder.id)
            #expect(info.role == .readWrite)
            #expect(info.isReceived)
        }
        #expect(try await world.alice.services.shares.info(forNote: world.deepNote.id)?.role == .owner)
    }

    @Test("Bob modifie une note, en crée une autre et termine une tâche : Alice reçoit tout")
    func guestWorksInFolder() async throws {
        let world = try await setUp(role: .readWrite)

        var edited = try #require(try await world.bob.note(world.note.id))
        edited.title = "Programme du séjour"
        edited.updatedAt = moment(60)
        _ = try await world.bob.services.notes.saveEdited(edited, basedOn: try await world.bob.note(world.note.id))
        let created = makeNote("Idées", "Plongée", spaceId: world.folder.id)
        try await world.bob.services.notes.save(created)
        try await world.bob.services.tasks.setDone(true, id: world.task.id)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud, rounds: 2)

        #expect(try await world.alice.note(world.note.id)?.title == "Programme du séjour")
        #expect(try await world.alice.note(created.id)?.spaceId == world.folder.id)
        #expect(try await world.alice.task(world.task.id)?.status == .done)
        #expect(world.bob.deniedSaves.isEmpty)
        // Ce que Bob a créé dans le dossier de quelqu'un d'autre ne part pas dans sa propre zone.
        let bobCloud = FakeCloud(ownerName: "bob")
        try await world.bob.sync(with: bobCloud, rounds: 2)
        #expect(bobCloud.fields(of: RecordKey(.note, created.id)) == nil)
    }

    @Test("En lecture seule, Bob ne modifie ni les notes, ni les tâches, ni les dossiers")
    func readOnlyFolder() async throws {
        let world = try await setUp(role: .readOnly)

        var note = try #require(try await world.bob.note(world.note.id))
        note.title = "Piraté"
        await #expect(throws: ReadOnlyError.self) { try await world.bob.services.notes.save(note) }
        var task = try #require(try await world.bob.task(world.task.id))
        task.title = "Piraté"
        await #expect(throws: ReadOnlyError.self) { try await world.bob.services.tasks.save(task) }
        await #expect(throws: ReadOnlyError.self) { try await world.bob.services.tasks.setDone(true, id: world.task.id) }
        var folder = try #require(try await world.bob.space(world.folder.id))
        folder.name = "Piraté"
        await #expect(throws: ReadOnlyError.self) { try await world.bob.services.spaces.save(folder) }

        // Il ne peut rien y supprimer non plus.
        try await world.bob.services.notes.trash(id: world.note.id)
        try await world.bob.services.tasks.trash(id: world.task.id)
        #expect(try await world.bob.note(world.note.id)?.deletedAt == nil)
        #expect(try await world.bob.task(world.task.id)?.deletedAt == nil)

        // Le serveur refuse aussi une écriture qui contourne l'app.
        try await world.bob.database.writer.write { db in
            try db.execute(sql: "UPDATE note SET title = 'Piraté' WHERE id = ?", arguments: [world.note.id])
        }
        try await world.bob.syncShared(with: world.cloud, as: "bob")
        #expect(world.bob.deniedSaves.contains(RecordKey(.note, world.note.id)))
        try await world.alice.sync(with: world.cloud)
        #expect(try await world.alice.note(world.note.id)?.title == "Programme")
    }

    @Test("Le rappel d'une tâche reste personnel, le favori aussi")
    func reminderIsPersonal() async throws {
        let world = try await setUp(role: .readWrite)

        var aliceTask = try #require(try await world.alice.task(world.task.id))
        aliceTask.reminderAt = moment(3_600)
        aliceTask.updatedAt = moment(30)
        try await world.alice.services.tasks.save(aliceTask)
        try await world.alice.sync(with: world.cloud, rounds: 2)
        try await world.bob.syncShared(with: world.cloud, as: "bob")
        // Le rappel d'Alice ne sonne pas chez Bob.
        #expect(try await world.bob.task(world.task.id)?.reminderAt == nil)

        var bobTask = try #require(try await world.bob.task(world.task.id))
        bobTask.reminderAt = moment(7_200)
        bobTask.updatedAt = moment(90)
        try await world.bob.services.tasks.save(bobTask)
        try await world.bob.services.tasks.setFavorite(true, id: world.task.id)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)

        #expect(try await world.bob.task(world.task.id)?.reminderAt != nil)
        #expect(try await world.alice.task(world.task.id)?.reminderAt?.timeIntervalSince1970 == moment(3_600).timeIntervalSince1970)
        #expect(try await world.alice.task(world.task.id)?.isFavorite == false)
        #expect(try await world.bob.pending().filter { $0.key.id == world.task.id }.isEmpty)
    }

    @Test("Dans un dossier partagé, le rangement est au propriétaire")
    func structureBelongsToOwner() async throws {
        let world = try await setUp(role: .readWrite)
        let mine = Space(name: "Chez Bob")
        try await world.bob.services.spaces.save(mine)
        let own = makeNote("À moi", "privé")
        try await world.bob.services.notes.save(own)

        await #expect(throws: SharedStructureError.self) { try await world.bob.services.notes.move(id: world.note.id, to: mine.id) }
        await #expect(throws: SharedStructureError.self) { try await world.bob.services.notes.move(id: world.note.id, to: nil) }
        await #expect(throws: SharedStructureError.self) { try await world.bob.services.tasks.move(id: world.task.id, to: nil) }
        await #expect(throws: SharedStructureError.self) { try await world.bob.services.spaces.move(id: world.sub.id, toParent: nil) }
        // Il ne met pas non plus ce qui est à lui dans le dossier de quelqu'un d'autre.
        await #expect(throws: SharedStructureError.self) { try await world.bob.services.notes.move(id: own.id, to: world.folder.id) }
        // Un sous-dossier reçu ne se supprime pas : il est à Alice.
        try await world.bob.services.spaces.trash(id: world.sub.id)
        #expect(try await world.bob.space(world.sub.id)?.deletedAt == nil)
        // Épingler le dossier est personnel.
        try await world.bob.services.spaces.setPinned(true, id: world.folder.id)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)
        #expect(try await world.alice.space(world.folder.id)?.isPinned == false)
    }

    @Test("Une note déplacée par Alice d'un dossier à l'autre suit chez Bob, mais Bob peut ranger la sienne ailleurs")
    func ownerReorganizes() async throws {
        let world = try await setUp(role: .readWrite)
        try await world.alice.services.notes.move(id: world.note.id, to: world.sub.id)
        try await world.alice.sync(with: world.cloud, rounds: 2)
        try await world.bob.syncShared(with: world.cloud, as: "bob")
        #expect(try await world.bob.note(world.note.id)?.spaceId == world.sub.id)
    }

    @Test("Quand Alice retire Bob, tout le dossier disparaît chez Bob sans rien supprimer chez Alice")
    func revokeFolder() async throws {
        let world = try await setUp(role: .readWrite)
        world.cloud.unshare(folder: world.folder.id, name: "bob")
        try await world.bob.syncShared(with: world.cloud, as: "bob")

        #expect(try await world.bob.space(world.folder.id) == nil)
        #expect(try await world.bob.space(world.sub.id) == nil)
        #expect(try await world.bob.note(world.note.id) == nil)
        #expect(try await world.bob.note(world.deepNote.id) == nil)
        #expect(try await world.bob.task(world.task.id) == nil)
        #expect(try await world.bob.pending().isEmpty)
        // Les rappels de ses tâches sont éteints.
        #expect(world.bob.reminders.synced.contains { $0.id == world.task.id && $0.deletedAt != nil })

        try await world.alice.sync(with: world.cloud)
        #expect(try await world.alice.note(world.note.id) != nil)
        #expect(try await world.alice.task(world.task.id) != nil)
        #expect(try await world.alice.services.shares.info(for: world.folder.id) == nil)
    }

    @Test("Quitter un dossier reçu le retire avec son contenu, les autres le gardent")
    func leaveFolder() async throws {
        let world = try await setUp(role: .readWrite)
        let token = try #require(world.cloud.token(forNote: world.folder.id))
        try await world.bob.store.removeShare(token: token)
        #expect(try await world.bob.space(world.folder.id) == nil)
        #expect(try await world.bob.note(world.deepNote.id) == nil)
        #expect(try await world.bob.pending().isEmpty)
        try await world.alice.sync(with: world.cloud)
        #expect(try await world.alice.note(world.deepNote.id) != nil)
    }

    @Test("Une note supprimée par Alice disparaît chez Bob sans passer par sa corbeille, et inversement")
    func deletions() async throws {
        let world = try await setUp(role: .readWrite)
        try await world.alice.services.notes.trash(id: world.note.id)
        try await world.alice.sync(with: world.cloud, rounds: 2)
        try await world.bob.syncShared(with: world.cloud, as: "bob")
        #expect(try await world.bob.note(world.note.id) == nil)

        // Bob supprime une tâche : Alice la retrouve dans sa corbeille, et Bob ne la garde pas dans la sienne.
        try await world.bob.services.tasks.trash(id: world.task.id)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)
        #expect(try await world.alice.task(world.task.id)?.deletedAt != nil)
        #expect(try await world.bob.task(world.task.id) == nil)
    }

    @Test("Les règles : un dossier ne se partage pas s'il contient un partage à part, une note d'un dossier partagé non plus")
    func blockers() async throws {
        let alice = try FakeDevice("Alice")
        let folder = Space(name: "Projet")
        let sub = Space(name: "Détails", parentId: folder.id)
        let note = makeNote("Seule", "texte", spaceId: sub.id)
        let loose = makeNote("Libre", "texte")
        try await alice.services.spaces.save(folder)
        try await alice.services.spaces.save(sub)
        try await alice.services.notes.save(note)
        try await alice.services.notes.save(loose)

        #expect(try await alice.services.shares.blocker(forSpace: folder.id) == nil)
        // Une note partagée à part dans le dossier empêche de le partager.
        try await alice.services.shares.save(ShareInfo(itemId: note.id, role: .owner, shareToken: "t1"))
        #expect(try await alice.services.shares.blocker(forSpace: folder.id) == .containsShared)
        try await alice.services.shares.remove(note.id)

        // Une fois le dossier partagé, ni ses notes ni ses sous-dossiers ne se partagent à part.
        try await alice.services.shares.save(ShareInfo(itemId: folder.id, kind: ShareInfo.spaceKind, role: .owner, shareToken: "t2"))
        #expect(try await alice.services.shares.blocker(forNote: note.id) == .inSharedFolder)
        #expect(try await alice.services.shares.blocker(forSpace: sub.id) == .containsShared)
        #expect(try await alice.services.shares.blocker(forSpace: folder.id) == nil, "Le dossier partagé peut encore recevoir quelqu'un")

        // Une note déjà partagée à part ne peut pas entrer dans le dossier partagé.
        try await alice.services.shares.save(ShareInfo(itemId: loose.id, role: .owner, shareToken: "t3"))
        await #expect(throws: ShareConflictError.self) { try await alice.services.notes.move(id: loose.id, to: folder.id) }
        // Une note libre peut y entrer.
        let free = makeNote("Libre 2", "texte")
        try await alice.services.notes.save(free)
        try await alice.services.notes.move(id: free.id, to: folder.id)
    }
}
