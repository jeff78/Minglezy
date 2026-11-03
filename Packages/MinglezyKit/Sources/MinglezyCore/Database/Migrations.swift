import GRDB

extension AppDatabase {
    /// Migrations versionnées. Une migration publiée ne se modifie jamais :
    /// tout changement de schéma passe par une nouvelle migration.
    ///
    /// Les colonnes de référence (`spaceId`, `noteId`…) n'ont volontairement pas
    /// de clé étrangère : CloudKit peut livrer une note avant son espace, et
    /// l'insertion ne doit pas échouer (voir D7 dans docs/DECISIONS.md).
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()

        migrator.registerMigration("v1-schema") { db in
            try db.create(table: Space.databaseTableName) { table in
                table.syncedColumns()
                table.column("kind", .text).notNull()
                table.column("name", .text).notNull()
                table.column("status", .text).notNull()
                table.column("parentId", .blob).indexed()
                table.column("sortOrder", .double).notNull().defaults(to: 0)
                table.column("color", .text)
            }

            try db.create(table: Note.databaseTableName) { table in
                table.syncedColumns()
                table.column("title", .text).notNull().defaults(to: "")
                table.column("blocks", .text).notNull().defaults(to: "[]")
                table.column("plainText", .text).notNull().defaults(to: "")
                table.column("spaceId", .blob).indexed()
                table.column("isFavorite", .boolean).notNull().defaults(to: false)
            }
            try db.create(indexOn: Note.databaseTableName, columns: ["updatedAt"])

            try db.create(table: TaskItem.databaseTableName) { table in
                table.syncedColumns()
                table.column("title", .text).notNull().defaults(to: "")
                table.column("details", .text).notNull().defaults(to: "")
                table.column("dueAt", .datetime).indexed()
                table.column("reminderAt", .datetime)
                // Une migration publiée ne dépend jamais du modèle : 2 était « normale » à l'époque (voir v2).
                table.column("priority", .integer).notNull().defaults(to: 2)
                table.column("status", .text).notNull()
                table.column("completedAt", .datetime)
                table.column("spaceId", .blob).indexed()
                table.column("sourceNoteId", .blob).indexed()
                table.column("isFavorite", .boolean).notNull().defaults(to: false)
            }

            try db.create(table: Attachment.databaseTableName) { table in
                table.syncedColumns()
                table.column("noteId", .blob).notNull().indexed()
                table.column("localFileName", .text).notNull()
                table.column("mimeType", .text).notNull()
                table.column("width", .integer)
                table.column("height", .integer)
            }
        }

        // La priorité gagne un niveau « aucune » et un niveau « moyenne ».
        // Avant : 1 basse, 2 normale, 3 haute. Après : 0 aucune, 1 basse, 2 moyenne, 3 haute.
        // Les anciennes tâches « normales » n'avaient pas de priorité choisie : elles passent à « aucune ».
        // La valeur par défaut de la colonne reste 2, sans effet : l'app écrit toujours la priorité.
        migrator.registerMigration("v2-priorite-aucune") { db in
            try db.execute(sql: "UPDATE task SET priority = 0 WHERE priority = 2")
        }

        return migrator
    }
}

private extension TableDefinition {
    /// Colonnes communes à toutes les tables synchronisées.
    func syncedColumns() {
        primaryKey("id", .blob)
        column("createdAt", .datetime).notNull()
        column("updatedAt", .datetime).notNull()
        column("deletedAt", .datetime).indexed()
    }
}
