import Foundation
import GRDB

/// Ce qu'une autre personne a fait dans ce qui est partagé (décision D113, jalon 4).
public enum ShareAction: String, Codable, Sendable, Equatable {
    case created
    case edited
    case completed
    case reopened
    case deleted
    /// Elle t'a mentionné (jalon 5).
    case mentioned
}

/// Une ligne du journal d'activité. Le journal est local : chaque appareil le construit à partir de ce qu'il reçoit, donc il commence
/// au premier partage reçu sur cet appareil.
public struct ShareActivity: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    /// La note, la tâche ou le dossier touché.
    public var itemId: UUID
    /// « note », « task » ou « space ».
    public var itemKind: String
    /// La racine du partage (la note ou le dossier partagé), pour lister l'activité d'un dossier entier.
    public var rootId: UUID
    public var personId: String
    public var personName: String
    public var action: ShareAction
    /// Le titre de l'élément à ce moment-là.
    public var title: String
    public var at: Date
    /// Vrai quand l'utilisateur a vu le changement (ouvert la note) : il n'est plus surligné.
    public var isSeen: Bool
    /// Les paragraphes que la personne a modifiés ou ajoutés, pour les surligner.
    public var highlights: [String]

    public init(
        id: UUID = UUID(),
        itemId: UUID,
        itemKind: String,
        rootId: UUID,
        personId: String,
        personName: String,
        action: ShareAction,
        title: String,
        at: Date = .now,
        isSeen: Bool = false,
        highlights: [String] = []
    ) {
        self.id = id
        self.itemId = itemId
        self.itemKind = itemKind
        self.rootId = rootId
        self.personId = personId
        self.personName = personName
        self.action = action
        self.title = title
        self.at = at
        self.isSeen = isSeen
        self.highlights = highlights
    }

    /// La phrase affichée, par exemple « Camille a modifié Courses ».
    public var sentence: String {
        let name = title.isEmpty ? Self.untitled(itemKind) : title
        return switch action {
        case .created: "\(personName) a ajouté \(name)"
        case .edited: "\(personName) a modifié \(name)"
        case .completed: "\(personName) a terminé \(name)"
        case .reopened: "\(personName) a rouvert \(name)"
        case .deleted: "\(personName) a supprimé \(name)"
        case .mentioned: "\(personName) t'a mentionné dans \(name)"
        }
    }

    private static func untitled(_ kind: String) -> String {
        switch kind {
        case "task": "une tâche"
        case "space": "un dossier"
        default: "une note"
        }
    }
}

extension ShareActivity: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "shareActivity"
}

/// Le journal d'activité et les notifications coupées, dans la base locale.
public final class ShareActivityRepository: Sendable {
    let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    /// L'activité d'un élément, ou de tout ce qui est dans le partage d'une racine, la plus récente d'abord.
    public func observe(itemId: UUID, limit: Int = 100) -> AsyncValueObservation<[ShareActivity]> {
        ValueObservation
            .tracking { db in
                try ShareActivity
                    .filter(Column("itemId") == itemId || Column("rootId") == itemId)
                    .order(Column("at").desc)
                    .limit(limit)
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }

    public func activity(itemId: UUID, limit: Int = 100) async throws -> [ShareActivity] {
        try await database.reader.read { db in
            try ShareActivity
                .filter(Column("itemId") == itemId || Column("rootId") == itemId)
                .order(Column("at").desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    // MARK: - Surlignage

    /// Les paragraphes d'une note que d'autres ont modifiés depuis qu'on l'a vue.
    public func highlights(noteId: UUID) async throws -> Set<String> {
        try await database.reader.read { db in try Self.highlights(noteId: noteId, in: db) }
    }

    /// Lecture immédiate, pour surligner dès l'ouverture de la note.
    public func highlightsNow(noteId: UUID) -> Set<String> {
        (try? database.reader.read { db in try Self.highlights(noteId: noteId, in: db) }) ?? []
    }

    public func observeHighlights(noteId: UUID) -> AsyncValueObservation<Set<String>> {
        ValueObservation
            .tracking { db in try Self.highlights(noteId: noteId, in: db) }
            .values(in: database.reader)
    }

    private static func highlights(noteId: UUID, in db: Database) throws -> Set<String> {
        let rows = try ShareActivity.filter(Column("itemId") == noteId && Column("isSeen") == false).fetchAll(db)
        return Set(rows.flatMap(\.highlights))
    }

    /// L'utilisateur a vu la note : plus rien n'y est surligné. Les lignes du journal restent.
    public func markSeen(itemId: UUID) async throws {
        try await database.writer.write { db in
            try db.execute(sql: "UPDATE shareActivity SET isSeen = 1 WHERE itemId = ? AND isSeen = 0", arguments: [itemId])
        }
    }

    /// Le nombre de changements non vus d'une note ou de ce qui est dans un partage.
    public func unseenCount(itemId: UUID) async throws -> Int {
        try await database.reader.read { db in
            try ShareActivity.filter((Column("itemId") == itemId || Column("rootId") == itemId) && Column("isSeen") == false).fetchCount(db)
        }
    }

    // MARK: - Notifications coupées

    public func isMuted(_ itemId: UUID) async throws -> Bool {
        try await database.reader.read { db in try Self.isMuted(itemId, in: db) }
    }

    public func observeMuted(_ itemId: UUID) -> AsyncValueObservation<Bool> {
        ValueObservation.tracking { db in try Self.isMuted(itemId, in: db) }.values(in: database.reader)
    }

    static func isMuted(_ itemId: UUID, in db: Database) throws -> Bool {
        try Bool.fetchOne(db, sql: "SELECT EXISTS (SELECT 1 FROM shareMute WHERE itemId = ?)", arguments: [itemId]) ?? false
    }

    /// Coupe ou rétablit les notifications d'une note ou d'un dossier partagé.
    public func setMuted(_ muted: Bool, itemId: UUID) async throws {
        try await database.writer.write { db in
            if muted {
                try db.execute(sql: "INSERT OR IGNORE INTO shareMute (itemId) VALUES (?)", arguments: [itemId])
            } else {
                try db.execute(sql: "DELETE FROM shareMute WHERE itemId = ?", arguments: [itemId])
            }
        }
    }

    /// Faut-il prévenir de ce changement ? Pas si on a coupé les notifications de l'élément ou de son partage.
    public func shouldNotify(_ activity: ShareActivity) async throws -> Bool {
        // Une mention prévient toujours : quelqu'un s'adresse à l'utilisateur.
        if activity.action == .mentioned { return true }
        return try await database.reader.read { db in
            try !Self.isMuted(activity.itemId, in: db) && !Self.isMuted(activity.rootId, in: db)
        }
    }
}
