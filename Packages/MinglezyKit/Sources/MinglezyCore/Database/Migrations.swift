import Foundation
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

        // Recherche plein texte (jalon 4). `searchIndex` est l'index FTS5 des notes et des tâches vivantes,
        // `searchEntry` fait le lien entre une ligne de l'index et son élément. Des déclencheurs tiennent
        // l'index à jour, quelle que soit l'origine de l'écriture (écran, synchronisation, purge).
        migrator.registerMigration("v3-recherche") { db in
            try db.execute(
                sql: """
                    CREATE TABLE searchEntry (
                        id INTEGER PRIMARY KEY AUTOINCREMENT,
                        kind TEXT NOT NULL,
                        itemId BLOB NOT NULL,
                        UNIQUE (kind, itemId)
                    );
                    CREATE VIRTUAL TABLE searchIndex USING fts5(
                        title, body,
                        tokenize = 'unicode61 remove_diacritics 2',
                        prefix = '2 3'
                    );
                    """
            )
            for source in SearchSource.all {
                try db.execute(sql: source.triggersAndBackfill)
            }
        }

        // Synchronisation iCloud (jalon 5). `syncPending` est la file des changements à envoyer, alimentée par des
        // déclencheurs : toute écriture locale (écran, conversion, purge de la corbeille) y laisse une trace.
        // `syncRecord` garde la dernière version vue sur le serveur de chaque élément (l'ancêtre commun pour
        // fusionner champ par champ) et les métadonnées CloudKit. `syncMeta` garde l'état du moteur et les réglages.
        migrator.registerMigration("v4-synchronisation") { db in
            try db.execute(
                sql: """
                    CREATE TABLE syncPending (
                        kind TEXT NOT NULL,
                        recordId BLOB NOT NULL,
                        operation TEXT NOT NULL,
                        PRIMARY KEY (kind, recordId)
                    );
                    CREATE TABLE syncRecord (
                        kind TEXT NOT NULL,
                        recordId BLOB NOT NULL,
                        systemFields BLOB,
                        base TEXT NOT NULL,
                        PRIMARY KEY (kind, recordId)
                    );
                    CREATE TABLE syncMeta (
                        key TEXT PRIMARY KEY,
                        value BLOB NOT NULL
                    );
                    """
            )
            for source in SyncSource.all {
                try db.execute(sql: source.triggersAndBackfill)
            }
        }

        // Les projets disparaissent (D56) : un espace est toujours un dossier, donc `kind` et `status` ne servent plus.
        // Les anciens projets deviennent des dossiers, avec leur contenu. Les envois en attente et les versions
        // gardées pour la fusion ne sont pas touchés : un champ que plus personne ne lit est simplement ignoré.
        migrator.registerMigration("v5-sans-projets") { db in
            try db.alter(table: Space.databaseTableName) { table in
                table.drop(column: "kind")
                table.drop(column: "status")
            }
        }

        // Tâches récurrentes (D61) : le rythme est facultatif, une tâche existante ne se répète pas. Les déclencheurs de
        // synchronisation sont sur la table entière, donc la nouvelle colonne part avec le reste.
        migrator.registerMigration("v6-recurrence") { db in
            try db.alter(table: "task") { table in
                table.add(column: "recurrence", .text)
            }
        }

        // Liste d'éléments dans une tâche (D65) : un texte JSON, vide par défaut. Comme pour la récurrence, les
        // déclencheurs de synchronisation couvrent la table entière.
        migrator.registerMigration("v7-liste") { db in
            try db.alter(table: "task") { table in
                table.add(column: "checklist", .text).notNull().defaults(to: "[]")
            }
        }

        // Dossiers épinglés (D80) : une colonne de plus, les déclencheurs de synchronisation couvrent la table entière.
        migrator.registerMigration("v8-dossiers-epingles") { db in
            try db.alter(table: Space.databaseTableName) { table in
                table.add(column: "isPinned", .boolean).notNull().defaults(to: false)
            }
        }

        // Dossiers intelligents (D81) : un nom et des critères enregistrés en JSON. Ils voyagent comme le reste.
        migrator.registerMigration("v9-dossiers-intelligents") { db in
            try db.create(table: "smartFolder") { table in
                table.syncedColumns()
                table.column("name", .text).notNull().defaults(to: "")
                table.column("rules", .text).notNull().defaults(to: "{}")
                table.column("sortOrder", .double).notNull().defaults(to: 0)
            }
            try db.execute(sql: SyncSource(table: "smartFolder", kind: "smartFolder").triggersAndBackfill)
        }

        // Texte lu dans les images, les scans et les PDF (D93). Table locale, sans déclencheur de synchronisation : le texte
        // se recalcule sur chaque appareil. Il entre dans l'index de recherche sous le genre `attachment`, la ligne de
        // l'index étant repérée par l'identifiant de la pièce jointe. Quand une pièce jointe est effacée pour de bon
        // (purge de la corbeille, suppression reçue d'iCloud), son texte part avec elle.
        migrator.registerMigration("v10-texte-des-pieces-jointes") { db in
            try db.execute(
                sql: """
                    CREATE TABLE attachmentText (
                        attachmentId BLOB PRIMARY KEY,
                        noteId BLOB NOT NULL,
                        text TEXT NOT NULL,
                        sourceUpdatedAt DATETIME NOT NULL
                    );
                    CREATE INDEX attachmentTextNote ON attachmentText (noteId);

                    CREATE TRIGGER attachmentTextSearchInsert AFTER INSERT ON attachmentText
                    WHEN new.text != ''
                    BEGIN
                        INSERT OR IGNORE INTO searchEntry (kind, itemId) VALUES ('attachment', new.attachmentId);
                        INSERT INTO searchIndex (rowid, title, body)
                            SELECT id, '', new.text FROM searchEntry WHERE kind = 'attachment' AND itemId = new.attachmentId;
                    END;

                    CREATE TRIGGER attachmentTextSearchUpdate AFTER UPDATE OF text ON attachmentText
                    BEGIN
                        DELETE FROM searchIndex
                            WHERE rowid IN (SELECT id FROM searchEntry WHERE kind = 'attachment' AND itemId = old.attachmentId);
                        INSERT OR IGNORE INTO searchEntry (kind, itemId)
                            SELECT 'attachment', new.attachmentId WHERE new.text != '';
                        INSERT INTO searchIndex (rowid, title, body)
                            SELECT id, '', new.text FROM searchEntry
                            WHERE kind = 'attachment' AND itemId = new.attachmentId AND new.text != '';
                    END;

                    CREATE TRIGGER attachmentTextSearchDelete AFTER DELETE ON attachmentText
                    BEGIN
                        DELETE FROM searchIndex
                            WHERE rowid IN (SELECT id FROM searchEntry WHERE kind = 'attachment' AND itemId = old.attachmentId);
                        DELETE FROM searchEntry WHERE kind = 'attachment' AND itemId = old.attachmentId;
                    END;

                    CREATE TRIGGER attachmentTextCleanup AFTER DELETE ON attachment
                    BEGIN
                        DELETE FROM attachmentText WHERE attachmentId = old.id;
                    END;
                    """
            )
        }

        // Mot de passe des notes verrouillées (D94). Une seule ligne : la clé qui chiffre les notes, elle-même chiffrée par une clé
        // tirée du mot de passe. Le mot de passe n'est jamais gardé. Table locale pour l'instant : elle voyagera vers iCloud
        // avec le jalon 2 de la sixième liste, quand un deuxième appareil devra ouvrir les mêmes notes.
        migrator.registerMigration("v11-mot-de-passe-des-notes") { db in
            try db.execute(
                sql: """
                    CREATE TABLE noteLock (
                        id INTEGER PRIMARY KEY CHECK (id = 1),
                        salt BLOB NOT NULL,
                        iterations INTEGER NOT NULL,
                        wrappedKey BLOB NOT NULL,
                        createdAt DATETIME NOT NULL
                    );
                    """
            )
        }

        // Le mot de passe voyage vers iCloud (D97). La table `noteLock` de la migration précédente garde un seul mot de passe ; elle est
        // remplacée par une ligne synchronisée qui porte toutes les clés (`NoteKeyRing`). Un mot de passe déjà créé est repris.
        migrator.registerMigration("v12-trousseau-synchronise") { db in
            let old = try Row.fetchOne(db, sql: "SELECT salt, iterations, wrappedKey, createdAt FROM noteLock WHERE id = 1")
            try db.drop(table: "noteLock")
            try db.create(table: "noteLock") { table in
                table.syncedColumns()
                table.column("keys", .text).notNull().defaults(to: #"{"keys":[]}"#)
            }
            if let old {
                let created: Date = old["createdAt"]
                let milliseconds = created.databaseMilliseconds
                let entry: [String: Any] = [
                    "keyId": UUID().uuidString,
                    "salt": (old["salt"] as Data).base64EncodedString(),
                    "iterations": old["iterations"] as Int,
                    "wrapped": (old["wrappedKey"] as Data).base64EncodedString(),
                    "createdAt": milliseconds,
                    "updatedAt": milliseconds,
                ]
                let json = try JSONSerialization.data(withJSONObject: ["keys": [entry]], options: [.sortedKeys])
                try db.execute(
                    sql: "INSERT INTO noteLock (id, createdAt, updatedAt, deletedAt, keys) VALUES (?, ?, ?, NULL, ?)",
                    arguments: [UUID(uuidString: "6E6F7465-4C4F-434B-8000-000000000001"), created, created, String(decoding: json, as: UTF8.self)]
                )
            }
            try db.execute(sql: SyncSource(table: "noteLock", kind: "noteLock").triggersAndBackfill)
        }

        // Ordre des tâches choisi à la main (D101) : un nombre facultatif, vide tant que la tâche n'a pas été déplacée. Les
        // déclencheurs de synchronisation couvrent la table entière.
        migrator.registerMigration("v13-ordre-des-taches") { db in
            try db.alter(table: "task") { table in
                table.add(column: "sortOrder", .double)
            }
        }

        // Partage (D113). `shareInfo` dit, pour un élément partagé, qui en est le propriétaire et ce que l'utilisateur a le droit d'en
        // faire. Rien ici ne part vers iCloud : c'est un état local, reconstruit à partir des partages reçus. `origin` est un
        // texte opaque pour tout sauf la couche de transport (zone et propriétaire pour CloudKit), vide pour ce qui est à soi.
        migrator.registerMigration("v14-partage") { db in
            try db.execute(
                sql: """
                    CREATE TABLE shareInfo (
                        itemId BLOB NOT NULL PRIMARY KEY,
                        kind TEXT NOT NULL,
                        role TEXT NOT NULL,
                        origin TEXT,
                        shareToken TEXT,
                        participants TEXT NOT NULL DEFAULT '[]'
                    );
                    CREATE INDEX shareInfoOrigin ON shareInfo (origin);
                    ALTER TABLE syncRecord ADD COLUMN origin TEXT;
                    """
            )
        }

        // Écrire à plusieurs (D113, jalon 3). Pour fusionner deux versions d'une note partagée bloc par bloc, il faut la version commune en
        // entier : `base` n'en garde que l'empreinte. Seules les notes partagées la gardent.
        migrator.registerMigration("v15-version-commune-des-notes") { db in
            try db.execute(sql: "ALTER TABLE syncRecord ADD COLUMN baseBlocks TEXT")
        }

        // Activité des collaborateurs (D113, jalon 4). Un journal local de ce que les autres ont fait dans ce qui est partagé, avec les
        // paragraphes qu'ils ont modifiés (à surligner tant qu'on ne les a pas vus), et les éléments dont on a coupé les notifications.
        // Rien ici ne part vers iCloud : chaque appareil construit son journal à partir de ce qui lui arrive.
        migrator.registerMigration("v16-activite-du-partage") { db in
            try db.execute(
                sql: """
                    CREATE TABLE shareActivity (
                        id BLOB NOT NULL PRIMARY KEY,
                        itemId BLOB NOT NULL,
                        itemKind TEXT NOT NULL,
                        rootId BLOB NOT NULL,
                        personId TEXT NOT NULL,
                        personName TEXT NOT NULL,
                        action TEXT NOT NULL,
                        title TEXT NOT NULL,
                        at DATETIME NOT NULL,
                        isSeen BOOLEAN NOT NULL DEFAULT 0,
                        highlights TEXT NOT NULL DEFAULT '[]'
                    );
                    CREATE INDEX shareActivityItem ON shareActivity (itemId);
                    CREATE INDEX shareActivityRoot ON shareActivity (rootId);
                    CREATE TABLE shareMute (itemId BLOB NOT NULL PRIMARY KEY);
                    """
            )
        }

        // Plusieurs rappels par tâche (D128). Le premier garde sa colonne `reminderAt`, pour que les anciennes versions de l'app
        // et l'export continuent de la lire. Les autres sont une liste JSON de dates, vide par défaut. Comme pour la récurrence,
        // les déclencheurs de synchronisation couvrent la table entière.
        migrator.registerMigration("v17-rappels-supplementaires") { db in
            try db.alter(table: "task") { table in
                table.add(column: "extraReminders", .text).notNull().defaults(to: "[]")
            }
        }

        // Blocs de temps (D128). L'heure de début est comptée en minutes depuis minuit le jour de l'échéance : elle suit l'échéance
        // quand la tâche change de jour. Deux nombres facultatifs, vides pour toutes les tâches existantes.
        migrator.registerMigration("v18-blocs-de-temps") { db in
            try db.alter(table: "task") { table in
                table.add(column: "startMinute", .integer)
                table.add(column: "durationMinutes", .integer)
            }
        }

        // Listes intelligentes de tâches (D128) : un nom et des critères enregistrés en JSON, comme les dossiers intelligents (D81).
        // Elles voyagent comme le reste.
        migrator.registerMigration("v19-listes-intelligentes-de-taches") { db in
            try db.create(table: "smartTaskList") { table in
                table.syncedColumns()
                table.column("name", .text).notNull().defaults(to: "")
                table.column("rules", .text).notNull().defaults(to: "{}")
                table.column("sortOrder", .double).notNull().defaults(to: 0)
            }
            try db.execute(sql: SyncSource(table: "smartTaskList", kind: "smartTaskList").triggersAndBackfill)
        }

        // Historique des versions des notes partagées (D129). Local à l'appareil, comme le journal d'activité (D117) : rien ne
        // voyage vers iCloud. Une note effacée pour de bon emporte ses versions.
        migrator.registerMigration("v20-versions-des-notes") { db in
            try db.execute(
                sql: """
                    CREATE TABLE noteVersion (
                        id BLOB PRIMARY KEY,
                        noteId BLOB NOT NULL,
                        title TEXT NOT NULL DEFAULT '',
                        blocks TEXT NOT NULL DEFAULT '[]',
                        personId TEXT,
                        personName TEXT,
                        savedAt DATETIME NOT NULL,
                        isStart BOOLEAN NOT NULL DEFAULT 0
                    );
                    CREATE INDEX noteVersionNote ON noteVersion (noteId, savedAt);
                    CREATE TRIGGER noteVersionCleanup AFTER DELETE ON note
                    BEGIN
                        DELETE FROM noteVersion WHERE noteId = old.id;
                    END;
                    """
            )
        }

        // Répétitions personnalisées (D145). La règle est un JSON à côté du rythme simple `recurrence`, qui ne change pas : une
        // ancienne version de l'app lit toujours le rythme de base. Vide pour toutes les tâches existantes.
        migrator.registerMigration("v21-repetitions-personnalisees") { db in
            try db.alter(table: "task") { table in
                table.add(column: "recurrenceRule", .text)
            }
        }

        // Recherche dans les quinze langues et index effacé pour de bon (D147). Le nouveau découpeur trouve un mot au milieu
        // d'une phrase japonaise ou chinoise et garde les voyelles de l'hindi. Avec `secure-delete`, un mot retiré de l'index
        // (note verrouillée, supprimée, texte d'image effacé) ne reste plus dans ses segments. Supprimer l'ancien index efface
        // aussi ce qu'il gardait : `secure_delete` écrase de zéros les pages libérées.
        migrator.registerMigration("v22-recherche-toutes-langues") { db in
            try db.execute(
                sql: """
                    DROP TABLE searchIndex;
                    CREATE VIRTUAL TABLE searchIndex USING fts5(
                        title, body,
                        tokenize = '\(SearchTokenizer.name)',
                        prefix = '2 3'
                    );
                    INSERT INTO searchIndex (searchIndex, rank) VALUES ('secure-delete', 1);
                    INSERT INTO searchIndex (rowid, title, body)
                        SELECT e.id, t.title, t.plainText FROM note t
                        JOIN searchEntry e ON e.kind = 'note' AND e.itemId = t.id
                        WHERE t.deletedAt IS NULL AND (t.title != '' OR t.plainText != '');
                    INSERT INTO searchIndex (rowid, title, body)
                        SELECT e.id, t.title, t.details FROM task t
                        JOIN searchEntry e ON e.kind = 'task' AND e.itemId = t.id
                        WHERE t.deletedAt IS NULL AND (t.title != '' OR t.details != '');
                    INSERT INTO searchIndex (rowid, title, body)
                        SELECT e.id, '', a.text FROM attachmentText a
                        JOIN searchEntry e ON e.kind = 'attachment' AND e.itemId = a.attachmentId
                        WHERE a.text != '';
                    """
            )
        }

        // Les notes récentes (liste, liens, Siri) se lisent par date sans trier toute la table : sans statistiques, SQLite
        // prenait l'index de `deletedAt` puis triait 10 000 notes (D147).
        migrator.registerMigration("v23-index-notes-recentes") { db in
            try db.execute(sql: "CREATE INDEX noteRecent ON note (updatedAt) WHERE deletedAt IS NULL")
        }

        return migrator
    }
}

/// Une table synchronisée et le nom de son type d'élément dans `syncPending`.
private struct SyncSource {
    let table: String
    let kind: String

    static let all = [
        SyncSource(table: "note", kind: "note"),
        SyncSource(table: "task", kind: "task"),
        SyncSource(table: "space", kind: "space"),
        SyncSource(table: "attachment", kind: "attachment"),
    ]

    /// Un ajout ou une modification demande un envoi. Une suppression pour de bon (purge de la corbeille)
    /// demande la suppression côté serveur. Les éléments déjà en base partent au premier envoi.
    var triggersAndBackfill: String {
        """
        CREATE TRIGGER \(table)SyncInsert AFTER INSERT ON \(table)
        BEGIN
            INSERT OR REPLACE INTO syncPending (kind, recordId, operation) VALUES ('\(kind)', new.id, 'save');
        END;

        CREATE TRIGGER \(table)SyncUpdate AFTER UPDATE ON \(table)
        BEGIN
            INSERT OR REPLACE INTO syncPending (kind, recordId, operation) VALUES ('\(kind)', new.id, 'save');
        END;

        CREATE TRIGGER \(table)SyncDelete AFTER DELETE ON \(table)
        BEGIN
            INSERT OR REPLACE INTO syncPending (kind, recordId, operation) VALUES ('\(kind)', old.id, 'delete');
        END;

        INSERT OR IGNORE INTO syncPending (kind, recordId, operation) SELECT '\(kind)', id, 'save' FROM \(table);
        """
    }
}

/// Ce qui alimente l'index de recherche : une table, sa colonne de titre, sa colonne de texte.
private struct SearchSource {
    let table: String
    let kind: String
    let title: String
    let body: String

    static let all = [
        SearchSource(table: "note", kind: "note", title: "title", body: "plainText"),
        SearchSource(table: "task", kind: "task", title: "title", body: "details"),
    ]

    /// Un élément n'est indexé que s'il est vivant et que son titre ou son texte n'est pas vide.
    private func isIndexable(_ row: String) -> String {
        "\(row).deletedAt IS NULL AND (\(row).\(title) != '' OR \(row).\(body) != '')"
    }

    /// Déclencheurs d'insertion, de modification et de suppression, puis reprise des éléments existants.
    var triggersAndBackfill: String {
        """
        CREATE TRIGGER \(table)SearchInsert AFTER INSERT ON \(table)
        WHEN \(isIndexable("new"))
        BEGIN
            INSERT OR IGNORE INTO searchEntry (kind, itemId) VALUES ('\(kind)', new.id);
            INSERT INTO searchIndex (rowid, title, body)
                SELECT id, new.\(title), new.\(body) FROM searchEntry WHERE kind = '\(kind)' AND itemId = new.id;
        END;

        CREATE TRIGGER \(table)SearchUpdate AFTER UPDATE OF \(title), \(body), deletedAt ON \(table)
        BEGIN
            DELETE FROM searchIndex
                WHERE rowid IN (SELECT id FROM searchEntry WHERE kind = '\(kind)' AND itemId = old.id);
            INSERT OR IGNORE INTO searchEntry (kind, itemId)
                SELECT '\(kind)', new.id WHERE \(isIndexable("new"));
            INSERT INTO searchIndex (rowid, title, body)
                SELECT id, new.\(title), new.\(body) FROM searchEntry
                WHERE kind = '\(kind)' AND itemId = new.id AND \(isIndexable("new"));
        END;

        CREATE TRIGGER \(table)SearchDelete AFTER DELETE ON \(table)
        BEGIN
            DELETE FROM searchIndex
                WHERE rowid IN (SELECT id FROM searchEntry WHERE kind = '\(kind)' AND itemId = old.id);
            DELETE FROM searchEntry WHERE kind = '\(kind)' AND itemId = old.id;
        END;

        INSERT OR IGNORE INTO searchEntry (kind, itemId)
            SELECT '\(kind)', id FROM \(table) WHERE \(isIndexable(table));
        INSERT INTO searchIndex (rowid, title, body)
            SELECT e.id, t.\(title), t.\(body) FROM \(table) t
            JOIN searchEntry e ON e.kind = '\(kind)' AND e.itemId = t.id
            WHERE \(isIndexable("t"));
        """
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
