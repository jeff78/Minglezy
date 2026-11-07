import Foundation
import GRDB
import MinglezyCore
import Testing

@testable import MinglezySync

/// L'activité des collaborateurs : qui a fait quoi, les paragraphes à surligner, les notifications coupées (décision D113, jalon 4).
@Suite("Activité des collaborateurs")
struct SharingActivityTests {
    private func lines(_ texts: [String]) -> [NoteBlock] { texts.map { NoteBlock(kind: .paragraph, text: $0) } }

    private struct World {
        let alice: FakeDevice
        let bob: FakeDevice
        let cloud: FakeCloud
        let note: Note
    }

    /// Alice partage une note ancienne avec Bob : à l'arrivée, rien n'est de l'activité du moment.
    private func setUp(created: Date = Date(timeIntervalSince1970: 1_700_000_000)) async throws -> World {
        let alice = try FakeDevice("Alice")
        let bob = try FakeDevice("Bob")
        let cloud = FakeCloud(ownerName: "alice")
        var note = Note(title: "Courses", now: created)
        note.setBlocks(lines(["Pain", "Lait"]))
        try await alice.services.notes.save(note)
        try await alice.sync(with: cloud, rounds: 2)
        cloud.share(note: note.id, with: "bob", role: .readWrite)
        try await alice.sync(with: cloud)
        try await bob.syncShared(with: cloud, as: "bob")
        return World(alice: alice, bob: bob, cloud: cloud, note: note)
    }

    private func edit(_ device: FakeDevice, _ id: UUID, at seconds: Double, texts: [String]) async throws {
        var note = try #require(try await device.note(id))
        let known = note
        note.setBlocks(lines(texts))
        note.updatedAt = moment(seconds)
        _ = try await device.services.notes.saveEdited(note, basedOn: known)
    }

    @Test("À l'acceptation, ce que le partage contenait déjà n'est pas de l'activité")
    func nothingOnFirstReceive() async throws {
        let world = try await setUp()
        #expect(world.bob.activities.isEmpty)
        #expect(try await world.bob.services.activity.activity(itemId: world.note.id).isEmpty)
    }

    @Test("Même quand la liste des personnes arrive avant la note, ce qui existait déjà n'est pas de l'activité, ce qui est neuf l'est")
    func backfillRuleWhenPeopleAreKnown() async throws {
        for (created, expected) in [(Date(timeIntervalSince1970: 1_700_000_000), 0), (Date.now, 1)] {
            let alice = try FakeDevice("Alice")
            let bob = try FakeDevice("Bob")
            let cloud = FakeCloud(ownerName: "alice")
            var note = Note(title: "Idée", now: created)
            note.setBlocks(lines(["texte"]))
            try await alice.services.notes.save(note)
            try await alice.sync(with: cloud, rounds: 2)
            cloud.share(note: note.id, with: "bob", role: .readWrite)
            try await alice.sync(with: cloud)

            try await bob.store.applyShare(try #require(cloud.snapshot(of: note.id, for: "bob")))
            let report = try await bob.store.apply(saves: cloud.sharedChanges(for: "bob", since: 0).saves)
            #expect(report.activities.count == expected, "créée \(created)")
            if expected == 1 { #expect(report.activities.first?.action == .created) }
        }
    }

    @Test("Quand Bob modifie la note, Alice reçoit « Bob a modifié Courses » avec le paragraphe à surligner")
    func editedByAnotherPerson() async throws {
        let world = try await setUp()
        try await edit(world.bob, world.note.id, at: 10, texts: ["Pain", "Lait", "Oeufs"])
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)

        let entry = try #require(world.alice.activities.first)
        #expect(entry.sentence == "Bob a modifié Courses")
        #expect(entry.action == .edited)
        #expect(entry.itemId == world.note.id)
        #expect(entry.highlights == ["Oeufs"])
        #expect(try await world.alice.services.activity.highlights(noteId: world.note.id) == ["Oeufs"])
        #expect(try await world.alice.services.activity.unseenCount(itemId: world.note.id) == 1)
        // Chez Bob, qui a écrit, rien n'est signalé.
        #expect(world.bob.activities.isEmpty)
    }

    @Test("Le surlignage disparaît quand la note est vue, le journal reste")
    func seenClearsHighlights() async throws {
        let world = try await setUp()
        try await edit(world.bob, world.note.id, at: 10, texts: ["Pain", "Lait", "Oeufs"])
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)

        try await world.alice.services.activity.markSeen(itemId: world.note.id)
        #expect(try await world.alice.services.activity.highlights(noteId: world.note.id).isEmpty)
        #expect(try await world.alice.services.activity.activity(itemId: world.note.id).count == 1)
        #expect(try await world.alice.services.activity.unseenCount(itemId: world.note.id) == 0)
    }

    @Test("Ce que fait le propriétaire arrive aussi chez l'invité, avec son nom")
    func ownerEditsSeenByGuest() async throws {
        let world = try await setUp()
        try await edit(world.alice, world.note.id, at: 10, texts: ["Pain", "Lait", "Beurre"])
        try await world.alice.sync(with: world.cloud, rounds: 2)
        try await world.bob.syncShared(with: world.cloud, as: "bob")
        let entry = try #require(world.bob.activities.first)
        #expect(entry.personName == "Alice")
        #expect(entry.sentence == "Alice a modifié Courses")
        #expect(world.alice.activities.isEmpty)
    }

    @Test("Une tâche terminée par un autre dans un dossier partagé : « a terminé »")
    func taskCompleted() async throws {
        let alice = try FakeDevice("Alice")
        let bob = try FakeDevice("Bob")
        let cloud = FakeCloud(ownerName: "alice")
        let old = Date(timeIntervalSince1970: 1_700_000_000)
        let folder = Space(name: "Maison", now: old)
        let task = TaskItem(title: "Sortir les poubelles", spaceId: folder.id, now: old)
        try await alice.services.spaces.save(folder)
        try await alice.services.tasks.save(task)
        try await alice.sync(with: cloud, rounds: 2)
        cloud.share(folder: folder.id, with: "bob", role: .readWrite)
        try await alice.sync(with: cloud)
        try await bob.syncShared(with: cloud, as: "bob")

        try await bob.services.tasks.setDone(true, id: task.id)
        try await bob.syncShared(with: cloud, as: "bob", rounds: 2)
        try await alice.sync(with: cloud)

        let entry = try #require(alice.activities.first)
        #expect(entry.action == .completed)
        #expect(entry.sentence == "Bob a terminé Sortir les poubelles")
        #expect(entry.rootId == folder.id, "L'activité d'un dossier réunit celle de ce qu'il contient")
        #expect(try await alice.services.activity.activity(itemId: folder.id).count == 1)
    }

    @Test("Un changement de favori ou de rangement n'est pas de l'activité")
    func personalChangesAreNotActivity() async throws {
        let world = try await setUp()
        try await world.bob.services.notes.setFavorite(true, id: world.note.id)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)
        #expect(world.alice.activities.isEmpty)
    }

    @Test("On peut couper les notifications d'une note ou d'un dossier, et les rétablir")
    func mute() async throws {
        let world = try await setUp()
        try await edit(world.bob, world.note.id, at: 10, texts: ["Pain", "Lait", "Oeufs"])
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)
        let entry = try #require(world.alice.activities.first)

        let activity = world.alice.services.activity
        #expect(try await activity.shouldNotify(entry))
        try await activity.setMuted(true, itemId: world.note.id)
        #expect(try await activity.isMuted(world.note.id))
        #expect(try await activity.shouldNotify(entry) == false)
        try await activity.setMuted(false, itemId: world.note.id)
        #expect(try await activity.shouldNotify(entry))

        // Couper le dossier coupe ce qu'il contient.
        var inFolder = entry
        inFolder.rootId = UUID()
        try await activity.setMuted(true, itemId: inFolder.rootId)
        #expect(try await activity.shouldNotify(inFolder) == false)
    }

    @Test("Les notes ouvertes à l'écran ne sont pas signalées")
    func openItems() {
        let open = OpenItems()
        let id = UUID()
        #expect(!open.contains(id))
        open.open(id)
        #expect(open.contains(id))
        open.close(id)
        #expect(!open.contains(id))
    }

    private func mention(of id: String, name: String, in text: String) -> NoteBlock {
        let range = (text as NSString).range(of: "@" + name)
        return NoteBlock(kind: .paragraph, text: text, spans: [NoteBlock.Span(location: range.location, length: range.length, mention: id)])
    }

    @Test("Quand Bob mentionne Alice, Alice reçoit « Bob t'a mentionné », même si les notifications de la note sont coupées")
    func mentioned() async throws {
        let world = try await setUp()
        try await world.alice.services.activity.setMuted(true, itemId: world.note.id)

        var note = try #require(try await world.bob.note(world.note.id))
        let known = note
        note.setBlocks(lines(["Pain", "Lait"]) + [mention(of: "alice", name: "Alice", in: "@Alice tu prends du beurre ?")])
        note.updatedAt = moment(10)
        _ = try await world.bob.services.notes.saveEdited(note, basedOn: known)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)

        let entry = try #require(world.alice.activities.first)
        #expect(entry.action == .mentioned)
        #expect(entry.sentence == "Bob t'a mentionné dans Courses")
        #expect(entry.highlights == ["@Alice tu prends du beurre ?"])
        #expect(try await world.alice.services.activity.shouldNotify(entry), "Une mention prévient toujours")
    }

    @Test("Une mention d'une autre personne, ou une mention qui existait déjà, n'est qu'une modification")
    func mentionOfSomeoneElse() async throws {
        let world = try await setUp()
        var note = try #require(try await world.bob.note(world.note.id))
        var known = note
        note.setBlocks(lines(["Pain", "Lait"]) + [mention(of: "carol", name: "Carol", in: "@Carol à toi")])
        note.updatedAt = moment(10)
        _ = try await world.bob.services.notes.saveEdited(note, basedOn: known)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)
        #expect(world.alice.activities.last?.action == .edited)

        // Une seconde modification de Bob, la mention d'Alice déjà là : pas de nouvelle mention.
        known = try #require(try await world.bob.note(world.note.id))
        note = known
        note.setBlocks(lines(["Pain", "Lait"]) + [mention(of: "alice", name: "Alice", in: "@Alice voilà")])
        note.updatedAt = moment(20)
        _ = try await world.bob.services.notes.saveEdited(note, basedOn: known)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)
        #expect(world.alice.activities.last?.action == .mentioned)

        known = try #require(try await world.bob.note(world.note.id))
        note = known
        note.setBlocks(lines(["Pain", "Lait"]) + [mention(of: "alice", name: "Alice", in: "@Alice voilà")] + lines(["Un ajout"]))
        note.updatedAt = moment(30)
        _ = try await world.bob.services.notes.saveEdited(note, basedOn: known)
        try await world.bob.syncShared(with: world.cloud, as: "bob", rounds: 2)
        try await world.alice.sync(with: world.cloud)
        #expect(world.alice.activities.last?.action == .edited, "La mention existait déjà")
    }
}
