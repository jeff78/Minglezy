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
        let tables = [
            "space", "note", "task", "attachment", "searchIndex", "searchEntry", "syncPending", "syncRecord", "syncMeta", "attachmentText", "noteLock", "shareInfo", "shareActivity", "shareMute",
        ]
        for table in tables {
            let exists = try database.reader.read { try $0.tableExists(table) }
            #expect(exists, "Table manquante \(table)")
        }
    }

    @Test("Réappliquer les migrations ne change rien")
    func migrationsAreIdempotent() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        _ = try AppDatabase(queue)
        _ = try AppDatabase(queue)
        let applied = try queue.read { try AppDatabase.migrator.appliedMigrations($0) }
        #expect(
            applied == [
                "v1-schema", "v2-priorite-aucune", "v3-recherche", "v4-synchronisation", "v5-sans-projets", "v6-recurrence", "v7-liste",
                "v8-dossiers-epingles", "v9-dossiers-intelligents", "v10-texte-des-pieces-jointes",
                "v11-mot-de-passe-des-notes",
                "v12-trousseau-synchronise",
                "v13-ordre-des-taches",
                "v14-partage",
                "v15-version-commune-des-notes",
                "v16-activite-du-partage",
                "v17-rappels-supplementaires",
                "v18-blocs-de-temps",
                "v19-listes-intelligentes-de-taches",
                "v20-versions-des-notes",
                "v21-repetitions-personnalisees",
                "v22-recherche-toutes-langues",
                "v23-index-notes-recentes",
            ])
    }

    @Test("La migration des priorités garde basse et haute, et passe « normale » à « aucune »")
    func priorityMigrationKeepsLowAndHigh() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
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

    @Test("La migration des tâches récurrentes garde les tâches existantes, qui ne se répètent pas")
    func recurrenceMigrationKeepsExistingTasks() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        try AppDatabase.migrator.migrate(queue, upTo: "v5-sans-projets")
        try queue.write { db in
            try db.execute(
                sql: """
                    INSERT INTO task (id, createdAt, updatedAt, title, details, priority, status, isFavorite)
                    VALUES (?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000', 'Appeler', '', 1, 'todo', 0)
                    """,
                arguments: [UUID()]
            )
        }
        _ = try AppDatabase(queue)

        let tasks = try queue.read { try TaskItem.fetchAll($0) }
        #expect(tasks.map(\.title) == ["Appeler"])
        #expect(tasks.first?.recurrence == nil)
        try queue.write { db in
            try db.execute(sql: "UPDATE task SET recurrence = 'weekly'")
        }
        #expect(try queue.read { try TaskItem.fetchAll($0) }.first?.recurrence == .weekly)
    }

    @Test("La migration de synchronisation met en file les données déjà présentes")
    func syncMigrationQueuesExistingData() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        try AppDatabase.migrator.migrate(queue, upTo: "v3-recherche")
        let note = Note(title: "Ancienne note", plainText: "texte", now: now)
        let task = TaskItem(title: "Ancienne tâche", now: now)
        try queue.write { db in
            try note.insert(db)
            // La table n'a pas encore la colonne du rythme : on écrit comme l'ancienne version, pas avec le modèle actuel.
            try db.execute(
                sql: """
                    INSERT INTO task (id, createdAt, updatedAt, title, details, priority, status, isFavorite)
                    VALUES (?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000', ?, '', 0, 'todo', 0)
                    """,
                arguments: [task.id, task.title]
            )
        }

        _ = try AppDatabase(queue)

        let pending = try queue.read { db in
            try Row.fetchAll(db, sql: "SELECT kind, recordId, operation FROM syncPending").map { row -> String in
                let id: UUID = row["recordId"]
                return "\(row["kind"] as String) \(id) \(row["operation"] as String)"
            }
        }
        #expect(Set(pending) == ["note \(note.id) save", "task \(task.id) save"])
    }

    @Test("La migration sans projets garde tous les espaces, leur place et leur contenu")
    func projectsBecomeFolders() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        try AppDatabase.migrator.migrate(queue, upTo: "v4-synchronisation")
        let folderId = UUID()
        let projectId = UUID()
        let note = Note(title: "Billets", plainText: "texte", spaceId: projectId, now: now)
        try queue.write { db in
            func insertSpace(_ id: UUID, kind: String, name: String, status: String, parentId: UUID?) throws {
                try db.execute(
                    sql: """
                        INSERT INTO space (id, createdAt, updatedAt, kind, name, status, parentId, sortOrder)
                        VALUES (?, '2026-01-01 00:00:00.000', '2026-01-01 00:00:00.000', ?, ?, ?, ?, 0)
                        """,
                    arguments: [id, kind, name, status, parentId]
                )
            }
            try insertSpace(folderId, kind: "folder", name: "Voyages", status: "active", parentId: nil)
            try insertSpace(projectId, kind: "project", name: "Rome", status: "done", parentId: folderId)
            try note.insert(db)
        }

        _ = try AppDatabase(queue)

        let spaces = try queue.read { try Space.fetchAll($0) }
        #expect(Set(spaces.map(\.name)) == ["Voyages", "Rome"])
        #expect(spaces.first { $0.id == projectId }?.parentId == folderId)
        let columns = try queue.read { try $0.columns(in: "space").map(\.name) }
        #expect(!columns.contains("kind") && !columns.contains("status"))
        #expect(try queue.read { try Note.fetchOne($0, key: note.id) }?.spaceId == projectId)
    }

    @Test("Chaque écriture, modification ou suppression laisse une trace pour la synchronisation")
    func triggersTrackEveryWrite() throws {
        let database = try AppDatabase.inMemory()
        let note = Note(title: "Idée", now: now)
        func pending() throws -> [String] {
            try database.reader.read { db in
                try Row.fetchAll(db, sql: "SELECT operation FROM syncPending").map { $0["operation"] as String }
            }
        }

        try database.writer.write { try note.insert($0) }
        #expect(try pending() == ["save"])

        try database.writer.write { db in try db.execute(sql: "DELETE FROM syncPending") }
        try database.writer.write { db in
            _ = try Note.filter(key: note.id).updateAll(db, Column("isFavorite").set(to: true))
        }
        #expect(try pending() == ["save"])

        try database.writer.write { db in _ = try Note.deleteOne(db, key: note.id) }
        #expect(try pending() == ["delete"])
    }

    @Test("Une note est relue à l'identique")
    func noteRoundTrip() throws {
        let database = try AppDatabase.inMemory()
        let space = Space(name: "Mémoire de fin d'études", now: now)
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
