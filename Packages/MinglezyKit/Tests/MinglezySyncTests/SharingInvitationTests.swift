import Foundation
import MinglezyCore
import Testing

@testable import MinglezySync

/// Ce que voit la propriétaire quand elle invite quelqu'un, dans l'ordre où CloudKit le fait vraiment : le partage naît avec elle
/// seule, puis l'écran du système ajoute des personnes (en attente, puis acceptées). Retour de Jeff le 11 novembre 2026 : la
/// personne invitée n'apparaissait jamais dans « Voir le partage ».
@Suite("Invitations vues par la propriétaire")
struct SharingInvitationTests {
    private struct World {
        let alice: FakeDevice
        let cloud: FakeCloud
        let note: Note
        let token: String
    }

    private func setUp() async throws -> World {
        let alice = try FakeDevice("Alice")
        let cloud = FakeCloud(ownerName: "alice")
        let note = makeNote("Courses", "du lait")
        try await alice.services.notes.save(note)
        try await alice.sync(with: cloud, rounds: 2)
        // Le partage existe côté serveur avec une première personne, ce qui donne à la note sa référence au partage.
        cloud.share(note: note.id, with: "bob", role: .readWrite)
        try await alice.sync(with: cloud)
        let token = try #require(cloud.token(forNote: note.id))
        return World(alice: alice, cloud: cloud, note: note, token: token)
    }

    private func owner() -> SharedPerson {
        SharedPerson(id: "alice", name: "Alice", role: .owner, isCurrentUser: true)
    }

    @Test("Le partage naît avec la propriétaire seule, puis une invitation en attente apparaît")
    func pendingInvitationAppears() async throws {
        let world = try await setUp()
        let alice = world.alice
        let note = world.note

        // Création du partage : la propriétaire seule.
        try await alice.store.applyShare(ShareSnapshot(token: world.token, role: .owner, participants: [owner()]))
        #expect(try await alice.services.shares.info(for: note.id)?.participants.count == 1)

        // L'écran du système ajoute une personne qui n'a pas encore accepté : CloudKit ne donne alors que son adresse.
        let pending = SharedPerson(id: "invite-1", name: "camille@example.com", role: .readWrite)
        try await alice.store.applyShare(ShareSnapshot(token: world.token, role: .owner, participants: [owner(), pending]))

        let info = try #require(try await alice.services.shares.info(for: note.id))
        #expect(info.role == .owner)
        #expect(info.participants.map(\.name) == ["Alice", "camille@example.com"])
    }

    @Test("Quand la personne accepte, elle prend son vrai nom et garde son droit")
    func acceptanceReplacesTheInvitation() async throws {
        let world = try await setUp()
        let alice = world.alice
        let note = world.note

        let pending = SharedPerson(id: "invite-1", name: "camille@example.com", role: .readOnly)
        try await alice.store.applyShare(ShareSnapshot(token: world.token, role: .owner, participants: [owner(), pending]))
        let accepted = SharedPerson(id: "_camille", name: "Camille", role: .readOnly)
        try await alice.store.applyShare(ShareSnapshot(token: world.token, role: .owner, participants: [owner(), accepted]))

        let info = try #require(try await alice.services.shares.info(for: note.id))
        #expect(info.participants.map(\.name) == ["Alice", "Camille"])
        #expect(info.participants.last?.role == .readOnly)
    }

    @Test("Une modification de la note après l'invitation ne fait pas oublier les personnes")
    func editKeepsThePeople() async throws {
        let world = try await setUp()
        let alice = world.alice
        let cloud = world.cloud
        let note = world.note

        var edited = try #require(try await alice.note(note.id))
        edited.title = "Courses du samedi"
        edited.updatedAt = moment(60)
        _ = try await alice.services.notes.saveEdited(edited, basedOn: try await alice.note(note.id))
        try await alice.sync(with: cloud, rounds: 2)

        let info = try #require(try await alice.services.shares.info(for: note.id))
        #expect(info.participants.count == 2)
        #expect(info.shareToken == world.token)
    }

    @Test("Le partage de la propriétaire arrive avant la note : les personnes sont là quand la note arrive")
    func invitationBeforeNoteOnAnotherDevice() async throws {
        let world = try await setUp()
        // Le deuxième iPhone d'Alice : il reçoit le partage (avec les personnes), puis la note.
        let second = try FakeDevice("Alice 2")
        let pending = SharedPerson(id: "invite-1", name: "camille@example.com", role: .readWrite)
        try await second.store.applyShare(ShareSnapshot(token: world.token, role: .owner, participants: [owner(), pending]))
        try await second.sync(with: world.cloud, rounds: 2)

        let info = try #require(try await second.services.shares.info(for: world.note.id))
        #expect(info.role == .owner)
        #expect(info.participants.count >= 2)
    }
}
