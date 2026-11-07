import Foundation
import GRDB
import MinglezyCore

/// La part du magasin qui sait ce qui est partagé (décision D113). Rien ici ne connaît CloudKit.
extension SyncStore {
    /// Les champs d'une note qui sont à chacun : où elle est rangée, et si elle est en favori.
    static let personalFields = ["spaceId", "isFavorite"]

    static func withoutPersonal(_ fields: SyncFields, if received: Bool) -> SyncFields {
        guard received else { return fields }
        return fields.filter { !personalFields.contains($0.key) }
    }

    // MARK: - D'où vient un élément

    /// Vrai si la note, ou la note d'une pièce jointe, appartient à quelqu'un d'autre.
    static func isReceived(_ key: RecordKey, in db: Database) throws -> Bool {
        try shareInfo(of: key, in: db).map(\.isReceived) ?? false
    }

    private static func shareInfo(of key: RecordKey, in db: Database) throws -> ShareInfo? {
        switch key.kind {
        case .note:
            return try ShareInfo.fetchOne(db, key: key.id)
        case .attachment:
            guard let noteId = try UUID.fetchOne(db, sql: "SELECT noteId FROM attachment WHERE id = ?", arguments: [key.id])
            else { return nil }
            return try ShareInfo.fetchOne(db, key: noteId)
        default:
            return nil
        }
    }

    /// La zone d'où vient l'élément, ou `nil` s'il est dans celle de l'utilisateur. La dernière version vue du serveur le sait
    /// (c'est le seul moyen pour une suppression), sinon la note à laquelle l'élément appartient.
    static func origin(of key: RecordKey, in db: Database) throws -> String? {
        if let known = try String.fetchOne(
            db,
            sql: "SELECT origin FROM syncRecord WHERE kind = ? AND recordId = ?",
            arguments: [key.kind.rawValue, key.id]
        ) {
            return known
        }
        let info = try shareInfo(of: key, in: db)
        return info?.isReceived == true ? info?.origin : nil
    }

    /// La zone de chaque élément qui n'est pas dans celle de l'utilisateur. Les autres n'y sont pas.
    public func origins(of keys: [RecordKey]) async throws -> [UUID: String] {
        try await database.reader.read { db in
            var result: [UUID: String] = [:]
            for key in keys {
                if let origin = try Self.origin(of: key, in: db) { result[key.id] = origin }
            }
            return result
        }
    }

    // MARK: - L'état d'un partage

    private static func snapshotKey(_ token: String) -> String { "share:\(token)" }

    private static func loadSnapshot(_ token: String, in db: Database) throws -> ShareSnapshot? {
        guard
            let data = try Data.fetchOne(db, sql: "SELECT value FROM syncMeta WHERE key = ?", arguments: [snapshotKey(token)])
        else { return nil }
        return try? JSONDecoder().decode(ShareSnapshot.self, from: data)
    }

    /// Met à jour l'état de partage de la note qui vient d'être reçue ou envoyée.
    static func noteShare(from record: SyncRecord, in db: Database) throws {
        let id = record.key.id
        let existing = try ShareInfo.fetchOne(db, key: id)
        let token = record.shareToken ?? existing?.shareToken
        let snapshot = try token.flatMap { try loadSnapshot($0, in: db) }

        if record.origin == nil, record.shareToken == nil {
            // Dans la zone de l'utilisateur et sans partage : jamais partagée, ou le partage a été arrêté.
            if existing?.role == .owner { _ = try ShareInfo.deleteOne(db, key: id) }
            return
        }
        var info =
            existing
            ?? ShareInfo(itemId: id, role: record.origin == nil ? .owner : .readOnly, origin: record.origin)
        info.origin = record.origin
        info.shareToken = token
        if let snapshot {
            info.role = record.origin == nil ? .owner : snapshot.role
            info.participants = snapshot.participants
        }
        try info.save(db)
    }

    /// Le transport décrit un partage : on le retient, et on met à jour la note concernée, qu'elle soit déjà là ou non.
    public func applyShare(_ snapshot: ShareSnapshot) async throws {
        try await database.writer.write { db in
            let data = try JSONEncoder().encode(snapshot)
            try db.execute(
                sql: "INSERT OR REPLACE INTO syncMeta (key, value) VALUES (?, ?)",
                arguments: [Self.snapshotKey(snapshot.token), data]
            )
            for var info in try ShareInfo.filter(Column("shareToken") == snapshot.token).fetchAll(db) {
                info.role = info.isReceived ? snapshot.role : .owner
                info.participants = snapshot.participants
                try info.save(db)
            }
        }
    }

    // MARK: - Un accès qui disparaît

    /// Le partage n'existe plus (le propriétaire l'a arrêté, nous a retiré, ou nous l'avons quitté). Une note reçue disparaît
    /// de cet iPhone sans rien envoyer au serveur. Une note à soi redevient simplement non partagée.
    public func removeShare(token: String) async throws {
        let files = try await database.writer.write { db -> [UUID] in
            try db.execute(sql: "DELETE FROM syncMeta WHERE key = ?", arguments: [Self.snapshotKey(token)])
            var files: [UUID] = []
            for info in try ShareInfo.filter(Column("shareToken") == token).fetchAll(db) {
                if info.isReceived {
                    files += try Self.purgeReceivedNote(info.itemId, in: db)
                } else {
                    _ = try ShareInfo.deleteOne(db, key: info.itemId)
                }
            }
            return files
        }
        files.forEach { attachments.remove(id: $0) }
    }

    /// Tout ce qui vient de cette zone disparaît (la zone du propriétaire a été retirée de notre base partagée).
    public func removeReceived(origin: String? = nil) async throws {
        let files = try await database.writer.write { db -> [UUID] in
            var files: [UUID] = []
            let request = ShareInfo.filter(Column("role") != ShareRole.owner.rawValue)
            for info in try (origin.map { request.filter(Column("origin") == $0) } ?? request).fetchAll(db) {
                files += try Self.purgeReceivedNote(info.itemId, in: db)
            }
            return files
        }
        files.forEach { attachments.remove(id: $0) }
    }

    /// Retire une note reçue, ses pièces jointes et ses traces de synchronisation. Renvoie les fichiers à effacer.
    static func purgeReceivedNote(_ id: UUID, in db: Database) throws -> [UUID] {
        let attachmentIds = try UUID.fetchAll(db, sql: "SELECT id FROM attachment WHERE noteId = ?", arguments: [id])
        try db.execute(sql: "DELETE FROM attachment WHERE noteId = ?", arguments: [id])
        try db.execute(sql: "DELETE FROM note WHERE id = ?", arguments: [id])
        try db.execute(sql: "DELETE FROM shareInfo WHERE itemId = ?", arguments: [id])
        for gone in attachmentIds + [id] {
            // Les déclencheurs ont demandé une suppression au serveur : elle n'est pas à nous, et la zone n'est pas la nôtre.
            try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ?", arguments: [gone])
            try db.execute(sql: "DELETE FROM syncRecord WHERE recordId = ?", arguments: [gone])
        }
        return attachmentIds
    }

    /// Une note reçue modifiée seulement dans ses champs personnels (rangement, favori) n'a rien à envoyer à son propriétaire :
    /// on retire sa demande d'envoi. Sinon chaque favori ferait croire aux autres que la note a été modifiée.
    public func dropUnchangedReceivedSaves() async throws {
        try await database.writer.write { db in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT p.recordId FROM syncPending p JOIN shareInfo s ON s.itemId = p.recordId
                    WHERE p.kind = 'note' AND p.operation = 'save' AND s.role != 'owner'
                    """
            )
            for row in rows {
                let id: UUID = row["recordId"]
                let key = RecordKey(.note, id)
                guard let fields = try Self.loadFields(key, in: db), let base = try Self.loadBase(key, in: db) else { continue }
                if Self.withoutPersonal(fields.compact, if: true) == Self.withoutPersonal(base, if: true) {
                    try Self.removePending(key, operation: .save, in: db)
                }
            }
        }
    }

    // MARK: - Pour la couche de transport

    /// Le nom du partage d'une note, et d'où elle vient.
    public func shareDetails(forNote id: UUID) async throws -> ShareInfo? {
        try await database.reader.read { db in try ShareInfo.fetchOne(db, key: id) }
    }

    /// Les pièces jointes d'une note sont à renvoyer : elles doivent porter le lien vers la note pour entrer dans son partage.
    public func queueAttachments(ofNote id: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(
                sql: "INSERT OR REPLACE INTO syncPending (kind, recordId, operation) SELECT 'attachment', id, 'save' FROM attachment WHERE noteId = ?",
                arguments: [id]
            )
        }
    }

    /// Une modification que le serveur a refusée faute de droit d'écriture ne sera pas renvoyée.
    public func dropPending(id: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(sql: "DELETE FROM syncPending WHERE recordId = ?", arguments: [id])
        }
    }
}
