import Foundation

/// Un bloc du contenu d'une note : un paragraphe, un titre, un sous-titre, un titre secondaire, une liste, une citation, un bloc de texte,
/// une image, un tableau, un dessin, ou une pièce jointe (vidéo, son, fichier, lien, lieu). Une note est une liste ordonnée de blocs,
/// stockée en JSON dans la colonne `note.blocks`.
public struct NoteBlock: Codable, Sendable, Equatable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case paragraph
        /// Le plus grand des trois niveaux de titre (décision D77).
        case title
        /// Le niveau du milieu, appelé « Sous-titre » à l'écran.
        case heading
        /// Le plus discret des trois, appelé « Titre secondaire » à l'écran (décisions D73 et D78).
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
        /// Une vidéo, dont le fichier est une pièce jointe (décision D84).
        case video
        /// Un enregistrement ou un fichier son.
        case audio
        /// Un fichier quelconque, dont un PDF. Le texte du bloc est son nom.
        case file
        /// Un lien Internet : le texte est son titre, `url` son adresse.
        case link
        /// Un lieu : le texte est son nom, `latitude` et `longitude` sa position.
        case place
        /// Un dessin ou une écriture à la main, dont le fichier est une pièce jointe (décision D86).
        case drawing
        /// Le graphique d'une fonction (`y = 2x + 1`), dessiné à partir de son texte (décision D119). Pas de fichier : l'expression est le
        /// texte du bloc, et `attachmentId` ne sert que d'identifiant du bloc.
        case graph

        /// Les genres qui occupent un paragraphe à eux seuls, sans texte à écrire dedans.
        public var isAtomic: Bool {
            switch self {
            case .image, .table, .video, .audio, .file, .link, .place, .drawing, .graph: true
            default: false
            }
        }

        /// Les genres qui sont des pièces jointes : tout ce qui n'est ni du texte ni un tableau (décision D92).
        public static let attachmentKinds: [Kind] = [.image, .video, .audio, .file, .link, .place, .drawing]

        /// Les genres dont le contenu est un fichier rangé dans le magasin des pièces jointes (`attachmentId`).
        public var hasAttachmentFile: Bool {
            switch self {
            case .image, .video, .audio, .file, .drawing: true
            default: false
            }
        }
    }

    /// Une mise en forme à l'intérieur d'un bloc de texte : gras, italique, souligné (décision D74).
    public struct Style: OptionSet, Codable, Sendable, Hashable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let bold = Style(rawValue: 1)
        public static let italic = Style(rawValue: 2)
        public static let underline = Style(rawValue: 4)
        public static let strikethrough = Style(rawValue: 8)
    }

    /// Une couleur de texte (décisions D77 et D79). Soit l'une des onze teintes proposées, enregistrée par son nom (sa teinte
    /// exacte se règle à l'écran, selon le mode clair ou sombre), soit une couleur libre enregistrée par sa valeur,
    /// au format `#RRGGBB`, qui reste la même dans les deux modes. Une valeur ni nommée ni en hexadécimal est refusée.
    public struct TextColor: RawRepresentable, Hashable, Sendable, Codable {
        public let rawValue: String

        public init?(rawValue: String) {
            let hex = rawValue.uppercased()
            if Self.presetNames.contains(rawValue) {
                self.rawValue = rawValue
            } else if Self.components(ofHex: hex) != nil {
                self.rawValue = hex
            } else {
                return nil
            }
        }

        private init(preset name: String) { rawValue = name }

        public static let red = TextColor(preset: "red")
        public static let orange = TextColor(preset: "orange")
        public static let yellow = TextColor(preset: "yellow")
        public static let green = TextColor(preset: "green")
        public static let teal = TextColor(preset: "teal")
        public static let blue = TextColor(preset: "blue")
        public static let indigo = TextColor(preset: "indigo")
        public static let purple = TextColor(preset: "purple")
        public static let pink = TextColor(preset: "pink")
        public static let brown = TextColor(preset: "brown")
        public static let gray = TextColor(preset: "gray")

        /// Les teintes proposées d'un toucher, dans l'ordre du menu.
        public static let presets: [TextColor] = [red, orange, yellow, green, teal, blue, indigo, purple, pink, brown, gray]
        private static let presetNames = Set(presets.map(\.rawValue))

        /// Une couleur libre, à partir de ses composantes rouge, vert et bleu entre 0 et 1.
        public init(red: Double, green: Double, blue: Double) {
            func byte(_ value: Double) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
            rawValue = String(format: "#%02X%02X%02X", byte(red), byte(green), byte(blue))
        }

        /// Les composantes rouge, vert et bleu entre 0 et 1 d'une couleur libre. `nil` pour une des onze teintes.
        public var components: (red: Double, green: Double, blue: Double)? {
            Self.components(ofHex: rawValue)
        }

        public var isPreset: Bool { components == nil }

        private static func components(ofHex text: String) -> (red: Double, green: Double, blue: Double)? {
            guard text.count == 7, text.hasPrefix("#"), let value = UInt32(text.dropFirst(), radix: 16) else { return nil }
            return (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
        }
    }

    /// L'alignement d'un paragraphe. `leading` est l'alignement ordinaire, il n'est pas enregistré.
    public enum Alignment: String, Codable, Sendable, CaseIterable {
        case leading, center, trailing, justified
    }

    /// Une plage du texte du bloc qui porte une mise en forme. Les positions comptent en unités UTF-16, comme `NSRange`.
    public struct Span: Codable, Sendable, Equatable, Hashable {
        public var location: Int
        public var length: Int
        public var style: Style
        public var color: TextColor?
        /// L'identifiant de la personne mentionnée, quand la plage est une mention (décision D113, jalon 5). Le texte de la plage est
        /// « @ » suivi de son nom.
        public var mention: String?
        /// L'identifiant de la note visée, quand la plage est un lien vers une autre note (décision D119). Le texte de la plage est
        /// le titre de cette note, qui le suit quand il change.
        public var noteLink: String?
        /// Vrai quand la plage est le résultat d'un calcul (`12 × 3 = 36`, le `36`), recalculé quand les nombres changent (décision D119).
        /// Le texte du résultat est écrit dans le bloc : une ancienne version de l'app le lit comme du texte.
        public var isCalculation: Bool

        public init(
            location: Int,
            length: Int,
            style: Style = [],
            color: TextColor? = nil,
            mention: String? = nil,
            noteLink: String? = nil,
            isCalculation: Bool = false
        ) {
            self.location = location
            self.length = length
            self.style = style
            self.color = color
            self.mention = mention
            self.noteLink = noteLink
            self.isCalculation = isCalculation
        }

        private enum CodingKeys: String, CodingKey {
            case location = "at"
            case length = "len"
            case style
            case color
            case mention
            case noteLink = "note"
            case isCalculation = "calc"
        }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            location = try container.decode(Int.self, forKey: .location)
            length = try container.decode(Int.self, forKey: .length)
            style = try container.decodeIfPresent(Style.self, forKey: .style) ?? []
            // Une couleur inconnue (venant d'une version plus récente de l'app) est laissée de côté.
            color = try container.decodeIfPresent(String.self, forKey: .color).flatMap(TextColor.init(rawValue:))
            mention = try container.decodeIfPresent(String.self, forKey: .mention)
            noteLink = try container.decodeIfPresent(String.self, forKey: .noteLink)
            isCalculation = try container.decodeIfPresent(Bool.self, forKey: .isCalculation) ?? false
        }

        public func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(location, forKey: .location)
            try container.encode(length, forKey: .length)
            if !style.isEmpty { try container.encode(style, forKey: .style) }
            try container.encodeIfPresent(color, forKey: .color)
            try container.encodeIfPresent(mention, forKey: .mention)
            try container.encodeIfPresent(noteLink, forKey: .noteLink)
            if isCalculation { try container.encode(true, forKey: .isCalculation) }
        }
    }

    public var kind: Kind
    public var text: String
    public var isChecked: Bool
    /// Identifiant de la pièce jointe, pour les blocs image, vidéo, son et fichier.
    public var attachmentId: UUID?
    /// L'adresse d'un lien (`link`).
    public var url: String?
    /// La position d'un lieu (`place`), en degrés.
    public var latitude: Double?
    public var longitude: Double?
    /// La taille du dessin (`drawing`) sur son papier, en points : de quoi donner à sa carte la bonne hauteur sans lire le fichier
    /// (décision D89). `nil` pour un dessin plus ancien ou vide, et pour tout autre bloc.
    public var width: Int?
    public var height: Int?
    /// La tâche que cette case à cocher représente (décision D58). La tâche fait foi pour l'état fait ou à faire :
    /// `isChecked` n'en garde qu'une copie pour l'export et pour une tâche qui n'est pas encore arrivée.
    public var taskId: UUID?
    /// Les mises en forme du texte, triées et sans chevauchement. Vide pour un bloc sans gras, italique ni souligné.
    public var spans: [Span]
    /// Les cellules d'un tableau, ligne par ligne. Vide pour tout autre bloc. Une cellule peut tenir sur plusieurs lignes.
    public var cells: [[String]]
    /// Les mises en forme du texte de chaque cellule, rangées comme `cells`. Vide tant qu'aucune cellule n'est mise en forme,
    /// sinon de la même taille que `cells`.
    public var cellSpans: [[[Span]]]
    /// L'alignement du paragraphe.
    public var alignment: Alignment

    public init(
        kind: Kind = .paragraph,
        text: String = "",
        isChecked: Bool = false,
        attachmentId: UUID? = nil,
        url: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        width: Int? = nil,
        height: Int? = nil,
        taskId: UUID? = nil,
        spans: [Span] = [],
        cells: [[String]] = [],
        cellSpans: [[[Span]]] = [],
        alignment: Alignment = .leading
    ) {
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.attachmentId = attachmentId
        self.url = url
        self.latitude = latitude
        self.longitude = longitude
        self.width = width
        self.height = height
        self.taskId = taskId
        self.spans = spans
        self.cells = cells
        self.cellSpans = cellSpans
        self.alignment = alignment
    }

    /// Un bloc vide, sauf une image, un tableau ou une autre pièce jointe, ne compte pas comme du contenu.
    public var isBlank: Bool {
        !kind.isAtomic && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Un tableau de `rows` lignes et `columns` colonnes, aux cellules vides.
    public static func table(rows: Int = 2, columns: Int = 2) -> NoteBlock {
        NoteBlock(kind: .table, cells: Array(repeating: Array(repeating: "", count: max(1, columns)), count: max(1, rows)))
    }

    /// Les mises en forme ramenées au texte : hors limites coupées, vides retirées, voisines identiques fusionnées.
    public static func cleaned(_ spans: [Span], textLength: Int) -> [Span] {
        var result: [Span] = []
        for span in spans.sorted(by: { $0.location < $1.location }) {
            let start = max(0, span.location)
            // Une plage reçue d'un partage peut être n'importe quoi : l'addition ne doit jamais déborder (D147).
            let (sum, overflow) = span.location.addingReportingOverflow(max(0, span.length))
            let end = overflow ? textLength : min(textLength, sum)
            guard end > start, !span.style.isEmpty || span.color != nil || span.mention != nil || span.noteLink != nil || span.isCalculation
            else { continue }
            // Deux mentions, deux liens ou deux résultats voisins ne se fondent jamais en un.
            let isPlain = span.mention == nil && span.noteLink == nil && !span.isCalculation
            if let last = result.last, last.style == span.style, last.color == span.color, last.mention == nil, last.noteLink == nil,
                !last.isCalculation, isPlain, last.location + last.length == start
            {
                result[result.count - 1].length += end - start
            } else {
                result.append(
                    Span(
                        location: start, length: end - start, style: span.style, color: span.color,
                        mention: span.mention, noteLink: span.noteLink, isCalculation: span.isCalculation
                    )
                )
            }
        }
        return result
    }

    /// Les mises en forme de la cellule (ligne, colonne), ou aucune.
    public func spans(row: Int, column: Int) -> [Span] {
        guard cellSpans.indices.contains(row), cellSpans[row].indices.contains(column) else { return [] }
        return cellSpans[row][column]
    }

    /// Les mises en forme des cellules ramenées au texte de chacune, et `[]` si aucune cellule n'est mise en forme.
    public static func cleanedCellSpans(_ spans: [[[Span]]], cells: [[String]]) -> [[[Span]]] {
        let cleaned = cells.enumerated().map { rowIndex, row in
            row.enumerated().map { column, text -> [Span] in
                guard spans.indices.contains(rowIndex), spans[rowIndex].indices.contains(column) else { return [] }
                return Self.cleaned(spans[rowIndex][column], textLength: (text as NSString).length)
            }
        }
        return cleaned.allSatisfy { $0.allSatisfy(\.isEmpty) } ? [] : cleaned
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case text
        case checked
        case attachmentId
        case url
        case latitude = "lat"
        case longitude = "lon"
        case width = "w"
        case height = "h"
        case taskId
        case spans
        case cells
        case cellSpans
        case alignment = "align"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Un genre inconnu (venant d'une version plus récente de l'app) devient un paragraphe.
        let rawKind = try container.decodeIfPresent(String.self, forKey: .kind) ?? Kind.paragraph.rawValue
        kind = Kind(rawValue: rawKind) ?? .paragraph
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        isChecked = try container.decodeIfPresent(Bool.self, forKey: .checked) ?? false
        attachmentId = try container.decodeIfPresent(UUID.self, forKey: .attachmentId)
        url = try container.decodeIfPresent(String.self, forKey: .url)
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        width = try container.decodeIfPresent(Int.self, forKey: .width)
        height = try container.decodeIfPresent(Int.self, forKey: .height)
        // Une version plus ancienne de l'app ne connaît pas ce champ : elle le laisse de côté en lisant la note.
        taskId = try container.decodeIfPresent(UUID.self, forKey: .taskId)
        spans = try container.decodeIfPresent([Span].self, forKey: .spans) ?? []
        cells = try container.decodeIfPresent([[String]].self, forKey: .cells) ?? []
        cellSpans = try container.decodeIfPresent([[[Span]]].self, forKey: .cellSpans) ?? []
        // Un alignement inconnu (venant d'une version plus récente de l'app) devient l'alignement ordinaire.
        alignment = try container.decodeIfPresent(String.self, forKey: .alignment).flatMap(Alignment.init(rawValue:)) ?? .leading
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        if !text.isEmpty { try container.encode(text, forKey: .text) }
        if isChecked { try container.encode(true, forKey: .checked) }
        try container.encodeIfPresent(attachmentId, forKey: .attachmentId)
        try container.encodeIfPresent(url, forKey: .url)
        try container.encodeIfPresent(latitude, forKey: .latitude)
        try container.encodeIfPresent(longitude, forKey: .longitude)
        try container.encodeIfPresent(width, forKey: .width)
        try container.encodeIfPresent(height, forKey: .height)
        try container.encodeIfPresent(taskId, forKey: .taskId)
        if !spans.isEmpty { try container.encode(spans, forKey: .spans) }
        if !cells.isEmpty { try container.encode(cells, forKey: .cells) }
        if !cellSpans.isEmpty { try container.encode(cellSpans, forKey: .cellSpans) }
        if alignment != .leading { try container.encode(alignment, forKey: .alignment) }
    }
}

extension NoteBlock {
    /// L'adresse d'un lien, si elle est valide.
    public var linkURL: URL? {
        guard kind == .link, let url else { return nil }
        return LinkAddress.url(from: url)
    }

    /// Le lieu sur Plans d'Apple, ouvert par le système. `nil` pour tout autre bloc.
    public var mapsURL: URL? {
        guard kind == .place, let latitude, let longitude else { return nil }
        return URL(string: NoteMarkdown.mapsURL(text, latitude, longitude))
    }
}
