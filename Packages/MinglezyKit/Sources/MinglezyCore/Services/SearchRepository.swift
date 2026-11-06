import Foundation
import GRDB

/// Les caractères qui encadrent les mots trouvés dans les extraits.
/// Ce sont des caractères d'usage privé, qui ne risquent pas d'apparaître dans un texte.
public enum SearchMarkup {
    public static let start = "\u{E000}"
    public static let end = "\u{E001}"
}

/// Une note ou une tâche trouvée, avec son titre et un extrait où les mots trouvés sont encadrés par `SearchMarkup`.
public struct SearchResult: Identifiable, Sendable, Equatable {
    public enum Item: Sendable, Equatable {
        case note(Note)
        case task(TaskItem)
    }

    public let item: Item
    public let title: String
    public let snippet: String

    public var id: UUID {
        switch item {
        case .note(let note): note.id
        case .task(let task): task.id
        }
    }

    public init(item: Item, title: String, snippet: String) {
        self.item = item
        self.title = title
        self.snippet = snippet
    }
}

/// Recherche plein texte dans les notes et les tâches, sur l'index FTS5 de la base locale.
///
/// L'index ignore les accents et la casse. Chaque mot tapé est cherché comme début de mot,
/// donc « ecol » trouve « école ». Les mots tapés sont tous exigés.
public final class SearchRepository: Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    /// Les meilleurs résultats d'abord. Le titre compte davantage que le texte.
    ///
    /// Un mot précédé d'un dièse (`#voyage`) cherche une étiquette (décision D91) : seules les notes qui la portent sont
    /// renvoyées, les tâches n'ont pas d'étiquettes. Les autres mots se cherchent comme avant, et tout se cumule.
    public func search(_ text: String, limit: Int = 50) async throws -> [SearchResult] {
        let query = SearchQuery(text)
        if query.tags.isEmpty {
            guard let pattern = Self.matchPattern(for: text) else { return [] }
            return try await database.reader.read { db in try Self.fullText(db, pattern: pattern, kind: nil, limit: limit) }
        }
        return try await database.reader.read { db in
            if let pattern = Self.matchPattern(for: query.words) {
                // Le texte est cherché partout, puis on garde les notes qui portent les étiquettes : on en lit plus que
                // `limit`, sinon les premières ne seraient pas forcément celles qui ont l'étiquette.
                let found = try Self.fullText(db, pattern: pattern, kind: "note", limit: Self.tagCandidateLimit)
                return Array(found.filter { result in
                    guard case .note(let note) = result.item else { return false }
                    return query.accepts(note)
                }.prefix(limit))
            }
            let notes = try Note.fetchAll(
                db,
                sql: """
                    SELECT * FROM note
                    WHERE deletedAt IS NULL AND (instr(plainText, '#') > 0 OR instr(title, '#') > 0)
                    ORDER BY updatedAt DESC
                    """
            )
            return notes.lazy.filter(query.accepts).prefix(limit).map { note in
                SearchResult(item: .note(note), title: note.title, snippet: query.tagSnippet(for: note))
            }
        }
    }

    /// Combien de résultats du texte on lit avant de garder ceux qui ont l'étiquette demandée.
    private static let tagCandidateLimit = 1000

    private static func fullText(_ db: Database, pattern: String, kind: String?, limit: Int) throws -> [SearchResult] {
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT e.kind AS kind, e.itemId AS itemId,
                       highlight(searchIndex, 0, ?, ?) AS title,
                       snippet(searchIndex, 1, ?, ?, '…', 14) AS snippet
                FROM searchIndex
                JOIN searchEntry e ON e.id = searchIndex.rowid
                WHERE searchIndex MATCH ? AND (? IS NULL OR e.kind = ?)
                ORDER BY bm25(searchIndex, 8.0, 1.0)
                LIMIT ?
                """,
            arguments: [
                SearchMarkup.start, SearchMarkup.end, SearchMarkup.start, SearchMarkup.end, pattern, kind, kind, limit,
            ]
        )

        let noteIds = rows.compactMap { row -> UUID? in (row["kind"] as String) == "note" ? row["itemId"] : nil }
        let taskIds = rows.compactMap { row -> UUID? in (row["kind"] as String) == "task" ? row["itemId"] : nil }
        let notes = Dictionary(uniqueKeysWithValues: try Note.fetchAll(db, keys: noteIds).map { ($0.id, $0) })
        let tasks = Dictionary(uniqueKeysWithValues: try TaskItem.fetchAll(db, keys: taskIds).map { ($0.id, $0) })

        return rows.compactMap { row -> SearchResult? in
            let itemKind: String = row["kind"]
            let itemId: UUID = row["itemId"]
            let item: SearchResult.Item
            if itemKind == "note", let note = notes[itemId] {
                item = .note(note)
            } else if itemKind == "task", let task = tasks[itemId] {
                item = .task(task)
            } else {
                return nil
            }
            return SearchResult(item: item, title: row["title"], snippet: row["snippet"])
        }
    }

    /// Transforme ce que l'utilisateur a tapé en requête FTS5 : chaque mot est mis entre guillemets,
    /// donc il ne peut pas être pris pour un opérateur, puis suivi d'une étoile pour chercher les débuts de mots.
    /// Les mots d'une seule lettre sont ignorés, sauf s'il n'y en a pas d'autres (« l'école » ne cherche pas « l »).
    /// Renvoie `nil` quand il ne reste aucun mot.
    static func matchPattern(for text: String) -> String? {
        let words = text.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let longEnough = words.filter { $0.count > 1 }
        let kept = longEnough.isEmpty ? words : longEnough
        guard !kept.isEmpty else { return nil }
        return kept.map { "\"\($0)\"*" }.joined(separator: " ")
    }
}
