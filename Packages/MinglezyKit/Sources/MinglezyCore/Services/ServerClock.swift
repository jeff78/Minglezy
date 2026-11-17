import Foundation
import GRDB

/// L'heure du serveur iCloud vue au dernier échange, gardée dans `syncMeta` (D180).
///
/// La corbeille se vide selon l'horloge de l'iPhone. Une horloge très en avance effaçait pour de bon ce qui venait d'être supprimé,
/// et la suppression partait vers les autres appareils (A33, puis N4 dans `docs/AUDIT-2.md`). Avec la synchronisation, la purge ne va
/// donc pas au-delà de cette heure, plus un jour : le serveur, lui, a la bonne heure. Sans synchronisation, aucune heure n'est gardée,
/// et l'horloge de l'iPhone suffit, puisque rien ne part ailleurs.
public enum ServerClock {
    static let metaKey = "serverClock"
    /// La marge laissée après la dernière heure vue. Un échange par jour suffit pour que la corbeille se vide à l'heure.
    static let margin: TimeInterval = 86_400

    /// Retient cette heure du serveur si elle est plus récente que la dernière vue.
    public static func record(_ date: Date, in db: Database) throws {
        if let known = try lastSeen(in: db), known >= date { return }
        try db.execute(
            sql: "INSERT OR REPLACE INTO syncMeta (key, value) VALUES (?, ?)",
            arguments: [metaKey, Data(String(date.databaseMilliseconds).utf8)]
        )
    }

    /// Oublie l'heure du serveur : la synchronisation est éteinte, et la purge suit de nouveau l'horloge de l'iPhone.
    public static func forget(in db: Database) throws {
        try db.execute(sql: "DELETE FROM syncMeta WHERE key = ?", arguments: [metaKey])
    }

    /// La dernière heure du serveur vue, `nil` sans synchronisation.
    public static func lastSeen(in db: Database) throws -> Date? {
        guard let data = try Data.fetchOne(db, sql: "SELECT value FROM syncMeta WHERE key = ?", arguments: [metaKey]),
            let text = String(bytes: data, encoding: .utf8), let milliseconds = Int64(text)
        else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(milliseconds) / 1000)
    }

    /// Le moment qui compte pour la corbeille : l'horloge de l'iPhone, sans dépasser d'un jour la dernière heure du serveur.
    static func reference(now: Date, in db: Database) throws -> Date {
        guard let server = try lastSeen(in: db) else { return now }
        return min(now, server.addingTimeInterval(margin))
    }
}
