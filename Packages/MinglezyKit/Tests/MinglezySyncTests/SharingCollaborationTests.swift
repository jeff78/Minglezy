import Foundation
import GRDB
import MinglezyCore
import Testing

@testable import MinglezySync

/// Deux personnes qui écrivent dans la même note (décision D113, jalon 3) : la fusion se fait bloc par bloc, sans copie en conflit.
@Suite("Écrire à plusieurs avec deux comptes")
struct SharingCollaborationTests {
    private func lines(_ texts: [String]) -> [NoteBlock] { texts.map { NoteBlock(kind: .paragraph, text: $0) } }

    private struct World {
        let alice: FakeDevice
        let bob: FakeDevice
        let cloud: FakeCloud
        let note: Note
    }

    private func setUp(_ texts: [String], role: ShareRole = .readWrite) async throws -> World {
        let alice = try FakeDevice("Alice")
        let bob = try FakeDevice("Bob")
        let cloud = FakeCloud(ownerName: "alice")
        var note = Note(title: "Projet")
        note.setBlocks(lines(texts))
        try await alice.services.notes.save(note)
        try await alice.sync(with: cloud, rounds: 2)
        cloud.share(note: note.id, with: "bob", role: role)
        try await alice.sync(with: cloud)
        try await bob.syncShared(with: cloud, as: "bob")
        return World(alice: alice, bob: bob, cloud: cloud, note: note)
    }

    private func edit(_ device: FakeDevice, _ id: UUID, at seconds: Double, _ change: (inout Note) -> Void) async throws {
        var note = try #require(try await device.note(id))
        let known = note
        change(&note)
        note.updatedAt = moment(seconds)
        _ = try await device.services.notes.saveEdited(note, basedOn: known)
    }

    /// Les deux appareils échangent jusqu'à ce qu'il n'y ait plus rien à envoyer.
    private func settle(_ world: World) async throws {
        for _ in 0..<3 {
            try await world.alice.sync(with: world.cloud)
            try await world.bob.syncShared(with: world.cloud, as: "bob")
        }
    }

    @Test("Chacun écrit dans un paragraphe différent hors connexion : les deux textes se retrouvent des deux côtés, sans copie")
    func differentParagraphs() async throws {
        let world = try await setUp(["Objectif", "Budget", "Calendrier", "Équipe"])
        try await edit(world.alice, world.note.id, at: 10) { $0.setBlocks(lines(["Objectif", "Budget : 5 000 €", "Calendrier", "Équipe"])) }
        try await edit(world.bob, world.note.id, at: 20) { $0.setBlocks(lines(["Objectif", "Budget", "Calendrier : juin", "Équipe"])) }
        try await settle(world)

        let expected = ["Objectif", "Budget : 5 000 €", "Calendrier : juin", "Équipe"]
        for device in [world.alice, world.bob] {
            let notes = try await device.allNotes()
            #expect(notes.count == 1, "Pas de copie en conflit chez \(device.name)")
            #expect(notes.first?.blockList.map(\.text) == expected, "\(device.name) a les deux modifications")
        }
    }

    @Test("Deux phrases écrites dans le même paragraphe sont fusionnées")
    func sameParagraph() async throws {
        let world = try await setUp(["Le chat dort sur le canapé"])
        try await edit(world.alice, world.note.id, at: 10) { $0.setBlocks(lines(["Le gros chat dort sur le canapé"])) }
        try await edit(world.bob, world.note.id, at: 20) { $0.setBlocks(lines(["Le chat dort sur le canapé rouge"])) }
        try await settle(world)

        for device in [world.alice, world.bob] {
            #expect(try await device.allNotes().first?.blockList.map(\.text) == ["Le gros chat dort sur le canapé rouge"])
        }
    }

    @Test("Un paragraphe ajouté par l'un et un paragraphe supprimé par l'autre se combinent")
    func addAndDelete() async throws {
        let world = try await setUp(["A", "B", "C"])
        try await edit(world.alice, world.note.id, at: 10) { $0.setBlocks(lines(["A", "B", "C", "D"])) }
        try await edit(world.bob, world.note.id, at: 20) { $0.setBlocks(lines(["A", "C"])) }
        try await settle(world)

        for device in [world.alice, world.bob] {
            #expect(try await device.allNotes().first?.blockList.map(\.text) == ["A", "C", "D"])
        }
    }

    @Test("Les deux titres modifiés : le plus récent l'emporte des deux côtés")
    func titles() async throws {
        let world = try await setUp(["texte"])
        try await edit(world.alice, world.note.id, at: 10) { $0.title = "Titre d'Alice" }
        try await edit(world.bob, world.note.id, at: 20) { $0.title = "Titre de Bob" }
        try await settle(world)
        for device in [world.alice, world.bob] {
            #expect(try await device.allNotes().first?.title == "Titre de Bob")
            #expect(try await device.allNotes().count == 1)
        }
    }

    @Test("Une note qui n'est pas partagée garde la règle de la copie en conflit entre deux appareils")
    func privateNoteStillConflicts() async throws {
        let cloud = FakeCloud()
        let first = try FakeDevice("iPhone")
        let second = try FakeDevice("iPad")
        var note = Note(title: "Journal")
        note.setBlocks(lines(["Lundi"]))
        try await first.services.notes.save(note)
        try await first.sync(with: cloud, rounds: 2)
        try await second.sync(with: cloud, rounds: 2)

        try await edit(first, note.id, at: 10) { $0.setBlocks(lines(["Lundi, mardi"])) }
        try await edit(second, note.id, at: 20) { $0.setBlocks(lines(["Lundi, jeudi"])) }
        try await first.sync(with: cloud)
        try await second.sync(with: cloud, rounds: 2)
        #expect(try await second.allNotes().count == 2, "Une copie en conflit, comme avant")
    }
}
