import Foundation
import GRDB
import Testing

@testable import MinglezyCore

@Suite("Base locale")
struct AppDatabaseTests {
    /// GRDB stocke les dates à la milliseconde : une date fixe permet de
    /// comparer un enregistrement relu avec l'original.
    let now = Date(timeIntervalSince1970: 1_790_000_000)

    @Test("Les migrations créent toutes les tables")
    func migrationsCreateTables() throws {
        let database = try AppDatabase.inMemory()
        for table in ["space", "note", "task", "attachment", "searchIndex", "searchEntry"] {
            let exists = try database.reader.read { try $0.tableExists(table) }
            #expect(exists, "Table manquante \(table)")
        }
    }

    @Test("Réappliquer les migrations ne change rien")
    func migrationsAreIdempotent() throws {
        let queue = try DatabaseQueue()
        _ = try AppDatabase(queue)
        _ = try AppDatabase(queue)
        let applied = try queue.read { try AppDatabase.migrator.appliedMigrations($0) }
        #expect(applied == ["v1-schema", "v2-priorite-aucune", "v3-recherche"])
    }

    @Test("La migration des priorités garde basse et haute, et passe « normale » à « aucune »")
    func priorityMigrationKeepsLowAndHigh() throws {
        let queue = try DatabaseQueue()
        try AppDatabase.migrator.migrate(queue, upTo: "v1-schema")
        try queue.write { db in
            for (title, priority) in [("basse", 1), ("normale", 2), ("haute", 3)] {
                try db.execute(
                    sql: """
                        INSERT INTO task (id, createdAt, updatedAt, title, details, priority, status, isFavorite)
                        VALUES (?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000', ?, '', ?, 'todo', 0)
                        """,
                    arguments: [UUID(), title, priority]
                )
            }
        }
        _ = try AppDatabase(queue)

        let tasks = try queue.read { try TaskItem.fetchAll($0) }
        let byTitle = Dictionary(uniqueKeysWithValues: tasks.map { ($0.title, $0.priority) })
        #expect(byTitle == ["basse": .low, "normale": .unset, "haute": .high])
    }

    @Test("Une note est relue à l'identique")
    func noteRoundTrip() throws {
        let database = try AppDatabase.inMemory()
        let space = Space(kind: .project, name: "Mémoire de fin d'études", now: now)
        let note = Note(title: "Plan", plainText: "Introduction", spaceId: space.id, isFavorite: true, now: now)

        try database.writer.write { db in
            try space.insert(db)
            try note.insert(db)
        }

        let fetched = try database.reader.read { try Note.fetchOne($0, key: note.id) }
        #expect(fetched == note)
    }

    @Test("Une tâche garde sa priorité, son statut et sa note d'origine")
    func taskRoundTrip() throws {
        let database = try AppDatabase.inMemory()
        let sourceNoteId = UUID()
        let task = TaskItem(
            title: "Rendre le mémoire",
            dueAt: Date(timeIntervalSince1970: 1_800_000_000),
            priority: .high,
            sourceNoteId: sourceNoteId,
            now: now
        )

        try database.writer.write { try task.insert($0) }

        let fetched = try #require(try database.reader.read { try TaskItem.fetchOne($0, key: task.id) })
        #expect(fetched == task)
        #expect(fetched.priority == .high)
        #expect(fetched.status == .todo)
    }

    @Test("Un élément peut arriver avant son espace")
    func noteWithUnknownSpaceIsAccepted() throws {
        // CloudKit ne garantit pas l'ordre d'arrivée des enregistrements (D7).
        let database = try AppDatabase.inMemory()
        let note = Note(title: "Arrivée en avance", spaceId: UUID())
        try database.writer.write { try note.insert($0) }
        let count = try database.reader.read { try Note.fetchCount($0) }
        #expect(count == 1)
    }
}
