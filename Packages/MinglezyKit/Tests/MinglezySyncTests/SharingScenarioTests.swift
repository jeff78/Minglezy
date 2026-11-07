import Foundation
import GRDB
import MinglezyCore
import Testing

@testable import MinglezySync

/// Le partage d'une note entre deux comptes, avec un faux iCloud (décision D113). Alice est la propriétaire, Bob est invité.
@Suite("Partage entre deux comptes")
struct SharingScenarioTests {
    /// Alice a une note, la partage avec Bob, et les deux appareils sont à jour.
    private struct World {
        let alice: FakeDevice
        let bob: FakeDevice
        let cloud: FakeCloud
        let note: Note
    }

    private func setUp(role: ShareRole, images: Bool = false) async throws -> World {
        let alice = try FakeDevice("Alice")
        let bob = try FakeDevice("Bob")
        let cloud = FakeCloud(ownerName: "alice")
        let note = makeNote("Courses", "du lait")
        try await alice.services.notes.save(note)
        if images { _ = try await alice.services.notes.addImage(sampleJPEG(), noteId: note.id) }
        try await alice.sync(with: cloud, rounds: 2)
        cloud.share(note: note.id, with: "bob", role: role)
        try await alice.sync(with: cloud)
        try await bob.syncShared(with: cloud, as: "bob")
        return World(alice: alice, bob: bob, cloud: cloud, note: note)
    }

    @Test("Bob reçoit la note avec le droit de la modifier, Alice voit qu'elle est partagée")
    func receive() async throws {
        let world = try await setUp(role: .readWrite)
        let alice = world.alice
        let bob = world.bob
        let note = world.note

        let received = try #require(try await bob.note(note.id))
        #expect(received.title == "Courses")
        #expect(received.plainText.contains("du lait"))
        let info = try #require(try await bob.services.shares.info(for: note.id))
        #expect(info.role == .readWrite)
        #expect(info.isReceived)
        #expect(info.participants.map(\.name) == ["Alice", "Bob"])
        #expect(info.participants.first { $0.isCurrentUser }?.name == "Bob")

        let own = try #require(try await alice.services.shares.info(for: note.id))
        #expect(own.role == .owner)
        #expect(own.participants.count == 2)
    }

    @Test("Une modification de Bob arrive chez Alice")
    func editByGuest() async throws {
        let world = try await setUp(role: .readWrite)
        let alice = world.alice
        let bob = world.bob
        let cloud = world.cloud
        let note = world.note

        var edited = try #require(try await bob.note(note.id))
        edited.title = "Courses du samedi"
        edited.updatedAt = moment(60)
        _ = try await bob.services.notes.saveEdited(edited, basedOn: try await bob.note(note.id))
        try await bob.syncShared(with: cloud, as: "bob", rounds: 2)
        try await alice.sync(with: cloud)

        #expect(try await alice.note(note.id)?.title == "Courses du samedi")
        #expect(bob.deniedSaves.isEmpty)
    }

    @Test("En lecture seule, Bob ne peut pas modifier la note : l'app refuse, et le serveur aussi")
    func readOnly() async throws {
        let world = try await setUp(role: .readOnly)
        let alice = world.alice
        let bob = world.bob
        let cloud = world.cloud
        let note = world.note
        #expect(try await bob.services.shares.info(for: note.id)?.role == .readOnly)

        var edited = try #require(try await bob.note(note.id))
        edited.title = "Piraté"
        await #expect(throws: ReadOnlyError.self) { try await bob.services.notes.save(edited) }
        await #expect(throws: ReadOnlyError.self) { _ = try await bob.services.notes.saveEdited(edited, basedOn: nil) }

        // Une écriture qui contourne l'app est refusée par le serveur, et Alice garde sa note.
        try await bob.database.writer.write { db in
            try db.execute(sql: "UPDATE note SET title = 'Piraté' WHERE id = ?", arguments: [note.id])
        }
        try await bob.syncShared(with: cloud, as: "bob")
        #expect(bob.deniedSaves.contains(RecordKey(.note, note.id)))
        try await alice.sync(with: cloud)
        #expect(try await alice.note(note.id)?.title == "Courses")
    }

    @Test("Le rangement et le favori de Bob restent à Bob")
    func personalFields() async throws {
        let world = try await setUp(role: .readWrite)
        let alice = world.alice
        let bob = world.bob
        let cloud = world.cloud
        let note = world.note
        let folder = Space(name: "Chez Bob")
        try await bob.services.spaces.save(folder)

        try await bob.services.notes.move(id: note.id, to: folder.id)
        try await bob.services.notes.setFavorite(true, id: note.id)
        try await bob.syncShared(with: cloud, as: "bob", rounds: 2)

        #expect(try await bob.note(note.id)?.spaceId == folder.id)
        #expect(try await bob.note(note.id)?.isFavorite == true)
        try await alice.sync(with: cloud)
        #expect(try await alice.note(note.id)?.spaceId == nil)
        #expect(try await alice.note(note.id)?.isFavorite == false)
        // Rien à envoyer : les autres ne doivent pas croire que la note a changé.
        #expect(try await bob.pending().filter { $0.key.id == note.id }.isEmpty)
        // Et un changement d'Alice ne défait pas le rangement de Bob.
        var edited = try #require(try await alice.note(note.id))
        edited.title = "Courses 2"
        edited.updatedAt = moment(120)
        try await alice.services.notes.save(edited)
        try await alice.sync(with: cloud, rounds: 2)
        try await bob.syncShared(with: cloud, as: "bob")
        #expect(try await bob.note(note.id)?.title == "Courses 2")
        #expect(try await bob.note(note.id)?.spaceId == folder.id)
    }

    @Test("Une note reçue ne va jamais dans la zone iCloud de Bob")
    func neverInOwnZone() async throws {
        let world = try await setUp(role: .readWrite)
        let bob = world.bob
        let note = world.note
        let bobCloud = FakeCloud(ownerName: "bob")
        try await bob.sync(with: bobCloud, rounds: 2)
        #expect(bobCloud.fields(of: RecordKey(.note, note.id)) == nil)

        // Même après un changement de compte, qui remet tout dans la file.
        try await bob.switchAccount()
        let pending = try await bob.pending()
        #expect(!pending.contains { $0.key.id == note.id })
    }

    @Test("Bob ne peut pas mettre la note à la corbeille pour tout le monde")
    func guestCannotTrash() async throws {
        let world = try await setUp(role: .readWrite)
        let alice = world.alice
        let bob = world.bob
        let cloud = world.cloud
        let note = world.note
        try await bob.services.notes.trash(id: note.id)
        try await bob.syncShared(with: cloud, as: "bob")
        #expect(try await bob.note(note.id)?.deletedAt == nil)
        try await alice.sync(with: cloud)
        #expect(try await alice.note(note.id)?.deletedAt == nil)
    }

    @Test("Les images d'une note partagée arrivent avec elle")
    func attachments() async throws {
        let world = try await setUp(role: .readOnly, images: true)
        let bob = world.bob
        let note = world.note
        let count = try await bob.database.reader.read { db in
            try Attachment.filter(Column("noteId") == note.id).fetchCount(db)
        }
        #expect(count == 1)
    }

    @Test("Quand Alice retire Bob, la note disparaît chez Bob sans rien supprimer chez Alice")
    func revoke() async throws {
        let world = try await setUp(role: .readWrite, images: true)
        let alice = world.alice
        let bob = world.bob
        let cloud = world.cloud
        let note = world.note

        cloud.unshare(note: note.id, name: "bob")
        try await bob.syncShared(with: cloud, as: "bob")
        #expect(try await bob.note(note.id) == nil)
        #expect(try await bob.services.shares.info(for: note.id) == nil)
        #expect(try await bob.pending().isEmpty)
        let leftover = try await bob.database.reader.read { try Attachment.fetchCount($0) }
        #expect(leftover == 0)

        try await alice.sync(with: cloud)
        #expect(try await alice.note(note.id)?.title == "Courses")
        #expect(try await alice.services.shares.info(for: note.id) == nil)
        #expect(cloud.fields(of: RecordKey(.note, note.id)) != nil)
    }

    @Test("Quitter une note reçue : elle part de chez Bob, Alice garde la sienne et les autres aussi")
    func leave() async throws {
        let world = try await setUp(role: .readWrite)
        let alice = world.alice
        let bob = world.bob
        let cloud = world.cloud
        let note = world.note
        let token = try #require(cloud.token(forNote: note.id))

        try await bob.store.removeShare(token: token)
        #expect(try await bob.note(note.id) == nil)
        #expect(try await bob.pending().isEmpty)
        try await bob.syncShared(with: cloud, as: "bob")
        #expect(cloud.fields(of: RecordKey(.note, note.id)) != nil)
        try await alice.sync(with: cloud)
        #expect(try await alice.note(note.id) != nil)
    }

    @Test("Quand Alice arrête le partage, sa note n'est plus marquée partagée")
    func stopSharing() async throws {
        let world = try await setUp(role: .readWrite)
        let alice = world.alice
        let bob = world.bob
        let cloud = world.cloud
        let note = world.note
        cloud.unshare(note: note.id)
        try await alice.sync(with: cloud)
        #expect(try await alice.services.shares.info(for: note.id) == nil)
        try await bob.syncShared(with: cloud, as: "bob")
        #expect(try await bob.note(note.id) == nil)
    }

    @Test("Le partage peut arriver avant la note")
    func snapshotBeforeNote() async throws {
        let alice = try FakeDevice("Alice")
        let bob = try FakeDevice("Bob")
        let cloud = FakeCloud(ownerName: "alice")
        let note = makeNote("Idée", "texte")
        try await alice.services.notes.save(note)
        try await alice.sync(with: cloud, rounds: 2)
        cloud.share(note: note.id, with: "bob", role: .readOnly)

        let snapshot = try #require(cloud.snapshot(of: note.id, for: "bob"))
        try await bob.store.applyShare(snapshot)
        let changes = cloud.sharedChanges(for: "bob", since: 0)
        try await bob.store.apply(saves: changes.saves)

        #expect(try await bob.services.shares.info(for: note.id)?.role == .readOnly)
        #expect(try await bob.services.shares.info(for: note.id)?.participants.count == 2)
    }

    @Test("Tout ce qui vient d'autres personnes peut être retiré d'un coup, sans toucher à ce qui est à soi")
    func removeAllReceived() async throws {
        let world = try await setUp(role: .readWrite)
        let bob = world.bob
        let note = world.note
        let mine = makeNote("À moi", "privé")
        try await bob.services.notes.save(mine)

        try await bob.store.removeReceived()
        #expect(try await bob.note(note.id) == nil)
        #expect(try await bob.note(mine.id) != nil)
    }
}
