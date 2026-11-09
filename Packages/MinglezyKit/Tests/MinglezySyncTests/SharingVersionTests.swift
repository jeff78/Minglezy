import Foundation
import GRDB
import MinglezyCore
import Testing

@testable import MinglezySync

/// L'historique des versions d'une note partagée, construit sur chaque appareil (décision D129).
@Suite("Historique des versions entre deux comptes")
struct SharingVersionTests {
    private func lines(_ texts: [String]) -> [NoteBlock] { texts.map { NoteBlock(kind: .paragraph, text: $0) } }

    private func edit(_ device: FakeDevice, _ id: UUID, texts: [String]) async throws {
        var note = try #require(try await device.note(id))
        let known = note
        note.setBlocks(lines(texts))
        note.updatedAt = .now
        _ = try await device.services.notes.saveEdited(note, basedOn: known)
    }

    @Test("Chez Alice, la modification de Bob devient une version à son nom, après celle de départ")
    func receivedChangeIsAVersion() async throws {
        let alice = try FakeDevice("Alice")
        let bob = try FakeDevice("Bob")
        let cloud = FakeCloud(ownerName: "alice")
        var note = Note(title: "Courses", now: Date(timeIntervalSince1970: 1_700_000_000))
        note.setBlocks(lines(["Pain"]))
        try await alice.services.notes.save(note)
        try await alice.sync(with: cloud, rounds: 2)
        cloud.share(note: note.id, with: "bob", role: .readWrite)
        try await alice.sync(with: cloud)
        try await bob.syncShared(with: cloud, as: "bob")

        try await edit(bob, note.id, texts: ["Pain", "Lait"])
        try await bob.syncShared(with: cloud, as: "bob")
        try await alice.sync(with: cloud)

        let versions = try await alice.services.notes.versions(ofNote: note.id)
        #expect(versions.first?.plainText == "Pain\nLait")
        #expect(versions.first?.personId != nil)
        #expect(versions.first?.personName == "Bob")
        #expect(versions.last?.isStart == true)
        #expect(versions.last?.plainText == "Pain")

        // Chez Bob, sa propre modification est à lui.
        let bobVersions = try await bob.services.notes.versions(ofNote: note.id)
        #expect(bobVersions.first?.personId == nil)
        #expect(bobVersions.first?.plainText == "Pain\nLait")
    }
}
