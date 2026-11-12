import Foundation
import GRDB
import Testing

@testable import MinglezyCore

@Suite("Données d'exemple")
struct DemoDataTests {
    @Test("Les données d'exemple s'installent en entier")
    func installsEverything() async throws {
        let services = try AppServices.inMemory()
        try await DemoData.install(into: services)
        let counts = try await services.database.reader.read { db in
            (try Space.fetchCount(db), try Note.fetchCount(db), try TaskItem.fetchCount(db))
        }
        #expect(counts.0 == 4)
        #expect(counts.1 == 5)
        #expect(counts.2 == 7)
    }

    @Test("Le jeu de données du schéma remplit chaque champ envoyé à iCloud")
    func schemaDataFillsEveryField() async throws {
        let services = try AppServices.inMemory()
        try await DemoData.installSchema(into: services)
        try await services.database.reader.read { db in
            // Une note assez grosse pour voyager compressée (CloudKitMapping.packingThreshold, 200 000 octets).
            let biggest = try Note.fetchAll(db).map(\.blocks.utf8.count).max() ?? 0
            #expect(biggest > 200_000)
            #expect(biggest < 800_000)
            // Des rappels en plus, un bloc de temps, une liste d'éléments et les deux sortes de répétition.
            let tasks = try TaskItem.fetchAll(db)
            #expect(tasks.contains { !$0.extraReminders.isEmpty && $0.startMinute != nil && $0.durationMinutes != nil })
            #expect(tasks.contains { !$0.checklist.isEmpty && $0.recurrence != nil && $0.sourceNoteId != nil })
            #expect(tasks.contains { $0.recurrenceRule != nil })
            #expect(tasks.contains { $0.completedAt != nil })
            // Un élément à la corbeille de chaque sorte.
            #expect(try Note.filter(Column("deletedAt") != nil).fetchCount(db) == 1)
            #expect(tasks.filter { $0.deletedAt != nil }.count == 1)
            #expect(try Space.filter(Column("deletedAt") != nil).fetchCount(db) == 1)
            #expect(try SmartFolder.filter(Column("deletedAt") != nil).fetchCount(db) == 1)
            #expect(try SmartTaskList.filter(Column("deletedAt") != nil).fetchCount(db) == 1)
            #expect(try SmartTaskList.fetchCount(db) == 2)
        }
    }
}
