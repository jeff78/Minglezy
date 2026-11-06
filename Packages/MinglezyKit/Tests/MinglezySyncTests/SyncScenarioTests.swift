import Foundation
import GRDB
import Testing

@testable import MinglezyCore
@testable import MinglezySync

/// Deux iPhone et un iCloud : les scénarios du brief (section 9), premier échange, hors ligne et tâches.
@Suite("Synchronisation entre appareils")
struct SyncScenarioTests {
    // MARK: - Premier échange

    @Test("L'ordre choisi à la main voyage, et deux appareils qui déplacent des tâches différentes ne se contredisent pas")
    func manualTaskOrderTravels() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let tasks = ["A", "B", "C", "D"].enumerated().map { TaskItem(title: $1, now: moment(Double($0))) }
        for task in tasks { try await deviceA.services.tasks.save(task) }
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        // Premier déplacement sur A : D passe en tête, tout le groupe reçoit une place.
        try await deviceA.services.tasks.reorder(orderedIds: [tasks[3], tasks[0], tasks[1], tasks[2]].map(\.id), moved: tasks[3].id)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)
        #expect(try await deviceB.task(tasks[3].id)?.sortOrder != nil)
        #expect(try await deviceB.task(tasks[3].id)?.sortOrder == (try await deviceA.task(tasks[3].id)?.sortOrder))

        // Chacun déplace une tâche différente, hors ligne.
        try await deviceA.services.tasks.reorder(
            orderedIds: [tasks[3], tasks[1], tasks[0], tasks[2]].map(\.id), moved: tasks[1].id, now: moment(100))
        try await deviceB.services.tasks.reorder(
            orderedIds: [tasks[3], tasks[0], tasks[2], tasks[1]].map(\.id), moved: tasks[2].id, now: moment(101))
        try await deviceA.sync(with: cloud, rounds: 2)
        try await deviceB.sync(with: cloud, rounds: 2)
        try await deviceA.sync(with: cloud, rounds: 2)

        for device in [deviceA, deviceB] {
            let orders = try await [tasks[3], tasks[1], tasks[0], tasks[2]].asyncMap { try await device.task($0.id)?.sortOrder ?? .nan }
            #expect(orders.allSatisfy { !$0.isNaN })
            #expect(orders == orders.sorted(), "Les deux déplacements sont gardés, des deux côtés")
        }
    }

    @Test("Un nouvel appareil retrouve tout : espaces, notes, tâches et images")
    func newDeviceGetsEverything() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let space = Space(name: "Voyage")
        try await phone.services.spaces.save(space)
        let note = makeNote("Itinéraire", "Départ à Lisbonne", spaceId: space.id)
        try await phone.services.notes.save(note)
        let task = TaskItem(
            title: "Réserver le train",
            dueAt: moment(86_400),
            reminderAt: moment(90_000),
            priority: .high,
            spaceId: space.id,
            sourceNoteId: note.id,
            isFavorite: true,
            recurrence: .monthly
        )
        try await phone.services.tasks.save(task)
        let imageId = try #require(try await phone.services.notes.addImage(sampleJPEG(), noteId: note.id))

        try await phone.sync(with: cloud)
        #expect(try await phone.pending().isEmpty)
        #expect(cloud.recordCount == 4)

        let reinstalled = try FakeDevice("Nouvel iPhone")
        try await reinstalled.sync(with: cloud)

        #expect(try await reinstalled.space(space.id) == (try await phone.space(space.id)))
        #expect(try await reinstalled.note(note.id) == (try await phone.note(note.id)))
        #expect(try await reinstalled.task(task.id) == (try await phone.task(task.id)))
        #expect(reinstalled.attachments.data(for: imageId) == phone.attachments.data(for: imageId))
        #expect(try await reinstalled.pending().isEmpty)
    }

    @Test("Le texte reçu est tout de suite trouvable par la recherche")
    func receivedNoteIsSearchable() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        try await phone.services.notes.save(makeNote("École", "Réunion des parents"))
        try await phone.sync(with: cloud)

        let other = try FakeDevice("Autre")
        try await other.sync(with: cloud)
        let results = try await other.services.search.search("ecole")
        #expect(results.count == 1)
    }

    @Test("Un rappel reçu est programmé sur le nouvel appareil")
    func receivedReminderIsScheduled() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let task = TaskItem(title: "Médicament", reminderAt: .now.addingTimeInterval(3_600))
        try await phone.services.tasks.save(task)
        try await phone.sync(with: cloud)

        let other = try FakeDevice("Autre")
        try await other.sync(with: cloud)
        #expect(other.reminders.synced.contains { $0.id == task.id && $0.reminderAt != nil })
    }

    // MARK: - Hors ligne

    @Test("Hors ligne, tout reste en local, puis part au retour du réseau")
    func offlineThenOnline() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        cloud.isOnline = false
        let task = TaskItem(title: "Appeler")
        try await phone.services.tasks.save(task)
        try await phone.sync(with: cloud)
        #expect(cloud.recordCount == 0)
        #expect(try await phone.pending().count == 1)

        cloud.isOnline = true
        try await phone.sync(with: cloud)
        #expect(cloud.recordCount == 1)
        #expect(try await phone.pending().isEmpty)
    }

    // MARK: - Tâches : fusion champ par champ

    @Test("Des champs différents modifiés hors ligne sur deux appareils sont tous gardés")
    func differentFieldsMerge() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let task = TaskItem(title: "Appeler")
        try await deviceA.services.tasks.save(task)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        var onA = try #require(try await deviceA.task(task.id))
        onA.priority = .high
        onA.updatedAt = moment(100)
        try await deviceA.services.tasks.save(onA)

        var onB = try #require(try await deviceB.task(task.id))
        onB.dueAt = moment(86_400)
        onB.updatedAt = moment(200)
        try await deviceB.services.tasks.save(onB)

        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud, rounds: 2)
        try await deviceA.sync(with: cloud)

        for device in [deviceA, deviceB] {
            let merged = try #require(try await device.task(task.id))
            #expect(merged.priority == .high)
            #expect(merged.dueAt != nil)
            #expect(try await device.pending().isEmpty)
        }
        #expect(try await deviceA.task(task.id) == (try await deviceB.task(task.id)))
    }

    @Test("Le même champ modifié sur deux appareils prend la modification la plus récente")
    func lastWriteWinsAcrossDevices() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let task = TaskItem(title: "Appeler", priority: .low)
        try await deviceA.services.tasks.save(task)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        var onA = try #require(try await deviceA.task(task.id))
        onA.priority = .high
        onA.updatedAt = moment(100)
        try await deviceA.services.tasks.save(onA)
        var onB = try #require(try await deviceB.task(task.id))
        onB.priority = .medium
        onB.updatedAt = moment(200)
        try await deviceB.services.tasks.save(onB)

        // A envoie en premier, B arrive après avec la modification la plus récente.
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud, rounds: 2)
        try await deviceA.sync(with: cloud)

        #expect(try await deviceA.task(task.id)?.priority == .medium)
        #expect(try await deviceB.task(task.id)?.priority == .medium)
    }

    @Test("Une tâche terminée sur un appareil l'est aussi sur l'autre")
    func completionPropagates() async throws {
        let cloud = FakeCloud()
        let deviceA = try FakeDevice("A")
        let deviceB = try FakeDevice("B")
        let task = TaskItem(title: "Appeler")
        try await deviceA.services.tasks.save(task)
        try await deviceA.sync(with: cloud)
        try await deviceB.sync(with: cloud)

        try await deviceB.services.tasks.setDone(true, id: task.id)
        try await deviceB.sync(with: cloud)
        try await deviceA.sync(with: cloud)

        let onA = try #require(try await deviceA.task(task.id))
        #expect(onA.status == .done)
        #expect(onA.completedAt != nil)
    }
}

extension Sequence {
    fileprivate func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var result: [T] = []
        for element in self { result.append(try await transform(element)) }
        return result
    }
}
