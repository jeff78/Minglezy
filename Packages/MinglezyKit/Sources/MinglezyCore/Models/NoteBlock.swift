import Foundation

/// Un bloc du contenu d'une note : un paragraphe, un intertitre, une liste, une citation, un bloc de texte,
/// une image ou un tableau. Une note est une liste ordonnée de blocs, stockée en JSON dans la colonne `note.blocks`.
public struct NoteBlock: Codable, Sendable, Equatable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case paragraph
        case heading
        /// Un intertitre plus discret que `heading` (décision D73).
        case subheading
        case bullet
        /// Un élément de liste numérotée. Le numéro n'est pas stocké : il se déduit de la place dans la liste.
        case numbered
        case checkbox
        case quote
        /// Un bloc de texte en chasse fixe, pour un extrait de code ou une suite de commandes.
        case monospaced
        case image
        case table
    }

    /// Une mise en forme à l'intérieur d'un bloc de texte : gras, italique, souligné (décision D74).
    public struct Style: OptionSet, Codable, Sendable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let bold = Style(rawValue: 1)
        public static let italic = Style(rawValue: 2)
        public static let underline = Style(rawValue: 4)
    }

    /// Une plage du texte du bloc qui porte une mise en forme. Les positions comptent en unités UTF-16, comme `NSRange`.
    public struct Span: Codable, Sendable, Equatable, Hashable {
        public var location: Int
        public var length: Int
        public var style: Style

        public init(location: Int, length: Int, style: Style) {
            self.location = location
            self.length = length
            self.style = style
        }

        private enum CodingKeys: String, CodingKey {
            case location = "at"
            case length = "len"
            case style
        }
    }

    public var kind: Kind
    public var text: String
    public var isChecked: Bool
    /// Identifiant de la pièce jointe, pour les blocs image.
    public var attachmentId: UUID?
    /// La tâche que cette case à cocher représente (décision D58). La tâche fait foi pour l'état fait ou à faire :
    /// `isChecked` n'en garde qu'une copie pour l'export et pour une tâche qui n'est pas encore arrivée.
    public var taskId: UUID?
    /// Les mises en forme du texte, triées et sans chevauchement. Vide pour un bloc sans gras, italique ni souligné.
    public var spans: [Span]
    /// Les cellules d'un tableau, ligne par ligne. Vide pour tout autre bloc.
    public var cells: [[String]]

    public init(
        kind: Kind = .paragraph,
        text: String = "",
        isChecked: Bool = false,
        attachmentId: UUID? = nil,
        taskId: UUID? = nil,
        spans: [Span] = [],
        cells: [[String]] = []
    ) {
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.attachmentId = attachmentId
        self.taskId = taskId
        self.spans = spans
        self.cells = cells
    }

    /// Un bloc vide, sauf une image ou un tableau, ne compte pas comme du contenu.
    public var isBlank: Bool {
        kind != .image && kind != .table && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Un tableau de `rows` lignes et `columns` colonnes, aux cellules vides.
    public static func table(rows: Int = 2, columns: Int = 2) -> NoteBlock {
        NoteBlock(kind: .table, cells: Array(repeating: Array(repeating: "", count: max(1, columns)), count: max(1, rows)))
    }

    /// Les mises en forme ramenées au texte : hors limites coupées, vides retirées, voisines de même style fusionnées.
    public static func cleaned(_ spans: [Span], textLength: Int) -> [Span] {
        var result: [Span] = []
        for span in spans.sorted(by: { $0.location < $1.location }) {
            let start = max(0, span.location)
            let end = min(textLength, span.location + span.length)
            guard end > start, !span.style.isEmpty else { continue }
            if let last = result.last, last.style == span.style, last.location + last.length == start {
                result[result.count - 1].length += end - start
            } else {
                result.append(Span(location: start, length: end - start, style: span.style))
            }
        }
        return result
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case text
        case checked
        case attachmentId
        case taskId
        case spans
        case cells
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Un genre inconnu (venant d'une version plus récente de l'app) devient un paragraphe.
        let rawKind = try container.decodeIfPresent(String.self, forKey: .kind) ?? Kind.paragraph.rawValue
        kind = Kind(rawValue: rawKind) ?? .paragraph
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        isChecked = try container.decodeIfPresent(Bool.self, forKey: .checked) ?? false
        attachmentId = try container.decodeIfPresent(UUID.self, forKey: .attachmentId)
        // Une version plus ancienne de l'app ne connaît pas ce champ : elle le laisse de côté en lisant la note.
        taskId = try container.decodeIfPresent(UUID.self, forKey: .taskId)
        spans = try container.decodeIfPresent([Span].self, forKey: .spans) ?? []
        cells = try container.decodeIfPresent([[String]].self, forKey: .cells) ?? []
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        if !text.isEmpty { try container.encode(text, forKey: .text) }
        if isChecked { try container.encode(true, forKey: .checked) }
        try container.encodeIfPresent(attachmentId, forKey: .attachmentId)
        try container.encodeIfPresent(taskId, forKey: .taskId)
        if !spans.isEmpty { try container.encode(spans, forKey: .spans) }
        if !cells.isEmpty { try container.encode(cells, forKey: .cells) }
    }
}
