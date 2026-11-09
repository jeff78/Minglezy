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

    /// Ce où le texte a été trouvé quand ce n'est pas dans la note elle-même (décision D93).
    public enum FoundIn: Sendable, Equatable {
        case image, document
        /// Le texte d'une transcription (décision D119).
        case recording

        /// D'après le type de la pièce jointe : un PDF est un document, un son une transcription, le reste une image.
        init(mimeType: String) {
            self = mimeType == "application/pdf" ? .document : mimeType.hasPrefix("audio/") ? .recording : .image
        }
    }

    public let item: Item
    public let title: String
    public let snippet: String
    /// Vaut `nil` quand le texte est dans la note. Sinon c'est une pièce jointe de la note, dont le texte a été lu.
    public let foundIn: FoundIn?

    public var id: UUID {
        switch item {
        case .note(let note): note.id
        case .task(let task): task.id
        }
    }

    public init(item: Item, title: String, snippet: String, foundIn: FoundIn? = nil) {
        self.item = item
        self.title = title
        self.snippet = snippet
        self.foundIn = foundIn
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
    ///
    /// - Parameter includingMediaText: faux pour ne pas retrouver une note par le texte lu dans ses images, scans et PDF
    ///   (réservé à Minglezy Plus, décision D127). Le texte d'un son transcrit reste cherché.
    public func search(_ text: String, limit: Int = 50, includingMediaText: Bool = true) async throws -> [SearchResult] {
        let query = SearchQuery(text)
        if query.tags.isEmpty {
            guard let pattern = Self.matchPattern(for: text) else { return [] }
            return try await database.reader.read { db in
                try Self.fullText(db, pattern: pattern, limit: limit, includingMediaText: includingMediaText)
            }
        }
        return try await database.reader.read { db in
            if let pattern = Self.matchPattern(for: query.words) {
                // Le texte est cherché partout, puis on garde les notes qui portent les étiquettes : on en lit plus que
                // `limit`, sinon les premières ne seraient pas forcément celles qui ont l'étiquette.
                let found = try Self.fullText(
                    db, pattern: pattern, limit: Self.tagCandidateLimit, includingMediaText: includingMediaText
                )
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

    /// Change chaque fois que du texte de pièce jointe est lu ou effacé : l'écran de recherche relance alors la recherche en
    /// cours, car la lecture des images se fait en tâche de fond et peut finir pendant qu'on cherche (décision D93).
    public func observeAttachmentTextChanges() -> AsyncValueObservation<Int> {
        ValueObservation
            .tracking { db in try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM attachmentText WHERE text != ''") ?? 0 }
            .removeDuplicates()
            .values(in: database.reader)
    }

    /// Combien de résultats du texte on lit avant de garder ceux qui ont l'étiquette demandée.
    private static let tagCandidateLimit = 1000

    private static func fullText(_ db: Database, pattern: String, limit: Int, includingMediaText: Bool) throws -> [SearchResult] {
        // On lit un peu plus que `limit` : un texte de pièce jointe dont la note est déjà dans les résultats ne compte pas.
        let rows = try Row.fetchAll(
            db,
            sql: """
                SELECT e.kind AS kind, e.itemId AS itemId,
                       highlight(searchIndex, 0, ?, ?) AS title,
                       snippet(searchIndex, 1, ?, ?, '…', 14) AS snippet
                FROM searchIndex
                JOIN searchEntry e ON e.id = searchIndex.rowid
                WHERE searchIndex MATCH ?
                ORDER BY bm25(searchIndex, 8.0, 1.0)
                LIMIT ?
                """,
            arguments: [
                SearchMarkup.start, SearchMarkup.end, SearchMarkup.start, SearchMarkup.end, pattern, limit * 2,
            ]
        )

        func ids(_ kind: String) -> [UUID] {
            rows.compactMap { row in (row["kind"] as String) == kind ? row["itemId"] : nil }
        }
        let attachmentTexts = Dictionary(
            uniqueKeysWithValues: try AttachmentText.fetchAll(db, keys: ids("attachment")).map { ($0.attachmentId, $0) }
        )
        let files = Dictionary(uniqueKeysWithValues: try Attachment.fetchAll(db, keys: ids("attachment")).map { ($0.id, $0) })
        let noteIds = ids("note") + attachmentTexts.values.map(\.noteId)
        let notes = Dictionary(uniqueKeysWithValues: try Note.fetchAll(db, keys: noteIds).map { ($0.id, $0) })
        let tasks = Dictionary(uniqueKeysWithValues: try TaskItem.fetchAll(db, keys: ids("task")).map { ($0.id, $0) })

        var seenNotes = Set<UUID>()
        var results: [SearchResult] = []
        for row in rows {
            let kind: String = row["kind"]
            let itemId: UUID = row["itemId"]
            switch kind {
            case "note":
                guard let note = notes[itemId], seenNotes.insert(note.id).inserted else { continue }
                results.append(SearchResult(item: .note(note), title: row["title"], snippet: row["snippet"]))
            case "task":
                guard let task = tasks[itemId] else { continue }
                results.append(SearchResult(item: .task(task), title: row["title"], snippet: row["snippet"]))
            case "attachment":
                // Le texte d'une pièce jointe ne compte que si sa note est vivante et la montre encore : retirer une image
                // d'une note ne supprime pas son fichier (on peut annuler), son texte ne doit pas la faire trouver.
                guard let text = attachmentTexts[itemId], let note = notes[text.noteId], note.deletedAt == nil,
                    note.blocks.contains(itemId.uuidString)
                else { continue }
                let foundIn = SearchResult.FoundIn(mimeType: files[itemId]?.mimeType ?? "")
                // Sans Plus, le texte des images et des PDF ne fait pas trouver la note. Un autre texte de la même note le pourra.
                guard includingMediaText || foundIn == .recording, seenNotes.insert(note.id).inserted else { continue }
                results.append(SearchResult(item: .note(note), title: note.title, snippet: row["snippet"], foundIn: foundIn))
            default:
                continue
            }
        }
        return Array(results.prefix(limit))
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
