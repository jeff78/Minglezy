import Foundation
import Testing

@testable import MinglezyCore

/// La corbeille ne suit pas une horloge d'iPhone en avance quand iCloud donne la bonne heure (D180, N4 de `docs/AUDIT-2.md`).
@Suite("La corbeille et l'heure d'iCloud")
struct TrashClockTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    /// Une note mise à la corbeille il y a ce nombre de jours.
    private func trashed(_ title: String, daysAgo: Double, in services: AppServices) async throws -> Note {
        var note = Note(title: title, now: now)
        note.setBlocks([NoteBlock(text: "à garder")])
        note.deletedAt = now.addingTimeInterval(-daysAgo * 86_400)
        try await services.notes.save(note)
        return note
    }

    @Test("Avec iCloud, une horloge avancée de 31 jours n'efface que ce qui avait déjà 30 jours")
    func futureClockWithSync() async throws {
        let services = try AppServices.inMemory()
        let recent = try await trashed("Hier", daysAgo: 1, in: services)
        let old = try await trashed("Vieille", daysAgo: 40, in: services)
        try await services.database.writer.write { try ServerClock.record(now, in: $0) }

        let purged = try await services.trash.purgeExpired(now: now.addingTimeInterval(31 * 86_400))

        #expect(purged == 1)
        #expect(try await services.notes.note(id: recent.id) != nil, "Mise à la corbeille hier, elle reste")
        #expect(try await services.notes.note(id: old.id) == nil)
    }

    @Test("Avec iCloud, la corbeille se vide toujours à l'heure quand l'horloge est juste")
    func rightClockWithSync() async throws {
        let services = try AppServices.inMemory()
        let old = try await trashed("Vieille", daysAgo: 31, in: services)
        try await services.database.writer.write { try ServerClock.record(now, in: $0) }
        #expect(try await services.trash.purgeExpired(now: now) == 1)
        #expect(try await services.notes.note(id: old.id) == nil)
    }

    @Test("La liste de la corbeille suit la même heure : rien de ce qui reste n'est caché")
    func listFollowsTheSameClock() async throws {
        let services = try AppServices.inMemory()
        let recent = try await trashed("Hier", daysAgo: 1, in: services)
        try await services.database.writer.write { try ServerClock.record(now, in: $0) }
        var iterator = services.trash.observe(now: now.addingTimeInterval(31 * 86_400)).makeAsyncIterator()
        let contents = try await iterator.next()
        #expect(contents?.notes.map(\.id) == [recent.id])
    }

    @Test("Sans iCloud, la purge suit l'horloge de l'iPhone, comme avant")
    func withoutSyncTheDeviceClockCounts() async throws {
        let services = try AppServices.inMemory()
        _ = try await trashed("Hier", daysAgo: 1, in: services)
        #expect(try await services.trash.purgeExpired(now: now.addingTimeInterval(31 * 86_400)) == 1)
    }

    @Test("L'heure retenue ne recule jamais, et s'oublie")
    func clockOnlyMovesForward() async throws {
        let database = try AppDatabase.inMemory()
        try await database.writer.write { db in
            try ServerClock.record(now, in: db)
            try ServerClock.record(now.addingTimeInterval(-3_600), in: db)
        }
        #expect(try await database.reader.read { try ServerClock.lastSeen(in: $0) } == now)
        try await database.writer.write { try ServerClock.forget(in: $0) }
        #expect(try await database.reader.read { try ServerClock.lastSeen(in: $0) } == nil)
    }
}
