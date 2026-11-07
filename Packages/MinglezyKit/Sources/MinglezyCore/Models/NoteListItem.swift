import Foundation
import GRDB

/// Une note vue de loin, pour les listes (décision D80). On n'y lit ni son contenu entier ni ses images : seulement
/// de quoi l'afficher, la trier et la filtrer. Ouvrir la note relit la note entière.
public struct NoteListItem: Sendable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var title: String
    public var createdAt: Date
    public var updatedAt: Date
    public var spaceId: UUID?
    public var isFavorite: Bool
    /// Le début du texte brut.
    public var preview: String
    /// Les étiquettes du titre et du texte.
    public var tags: [String]
    public var hasChecklist: Bool
    public var hasTables: Bool
    /// La note contient au moins une pièce jointe : image, vidéo, son, fichier, dessin, lien ou lieu (décision D92).
    public var hasAttachments: Bool
    /// Le contenu de la note est chiffré (décision D94) : ni aperçu, ni image, ni étiquettes.
    public var isLocked: Bool
    /// L'identifiant de la première image de la note, s'il y en a une.
    public var firstImageId: UUID?
    /// Le droit de l'utilisateur sur la note quand elle est partagée, `nil` sinon (décision D113).
    public var shareRole: ShareRole?

    public var isShared: Bool { shareRole != nil }

    public var hasImages: Bool { firstImageId != nil }

    public init(
        id: UUID = UUID(),
        title: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        spaceId: UUID? = nil,
        isFavorite: Bool = false,
        preview: String = "",
        tags: [String] = [],
        hasChecklist: Bool = false,
        hasTables: Bool = false,
        hasAttachments: Bool = false,
        isLocked: Bool = false,
        firstImageId: UUID? = nil,
        shareRole: ShareRole? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.spaceId = spaceId
        self.isFavorite = isFavorite
        self.preview = preview
        self.tags = tags
        self.hasChecklist = hasChecklist
        self.hasTables = hasTables
        self.hasAttachments = hasAttachments
        self.isLocked = isLocked
        self.firstImageId = firstImageId
        self.shareRole = shareRole
    }

    /// Le titre de la note, ou sa première ligne à défaut. `nil` si la note n'a rien d'écrit.
    public var displayTitle: String? {
        NoteContent.suggestedTitle(title: title, plainText: preview)
    }

    /// La longueur du texte lu pour l'aperçu.
    static let previewLength = 400

    /// Vrai quand les blocs de la note contiennent un genre de pièce jointe.
    private static let attachmentCondition = NoteBlock.Kind.attachmentKinds
        .map { "instr(n.blocks, '\"kind\":\"\($0.rawValue)\"') > 0" }
        .joined(separator: " OR ")

    /// La requête qui donne une ligne par note vivante et non vide. Les notes à la corbeille et celles où rien n'a
    /// été écrit n'y sont pas.
    static let query = """
        SELECT n.id, n.title, n.createdAt, n.updatedAt, n.spaceId, n.isFavorite,
               substr(n.plainText, 1, \(previewLength)) AS preview,
               CASE WHEN instr(n.plainText, '#') > 0 THEN n.plainText ELSE '' END AS taggedText,
               instr(n.blocks, '"kind":"checkbox"') > 0 AS hasChecklist,
               instr(n.blocks, '"kind":"table"') > 0 AS hasTables,
               (\(attachmentCondition)) AS hasAttachments,
               substr(n.blocks, 1, \(NoteCipher.prefix.count)) = '\(NoteCipher.prefix)' AS isLocked,
               CASE WHEN instr(n.blocks, '"kind":"image"') > 0 THEN
                   (SELECT a.id FROM attachment a
                    WHERE a.noteId = n.id AND a.deletedAt IS NULL AND a.mimeType LIKE 'image/%' ORDER BY a.createdAt LIMIT 1)
               END AS firstImageId,
               COALESCE(
                   (SELECT s.role FROM shareInfo s WHERE s.itemId = n.id),
                   (SELECT s.role FROM shareInfo s WHERE s.itemId = n.spaceId),
                   (SELECT s.role FROM shareInfo s WHERE s.itemId = (SELECT sp.parentId FROM space sp WHERE sp.id = n.spaceId))
               ) AS shareRole
        FROM note n
        WHERE n.deletedAt IS NULL AND (n.title <> '' OR n.blocks <> '[]')
        """
}

extension NoteListItem: FetchableRecord {
    public init(row: Row) throws {
        let title: String = row["title"]
        let taggedText: String = row["taggedText"]
        self.init(
            id: row["id"],
            title: title,
            createdAt: row["createdAt"],
            updatedAt: row["updatedAt"],
            spaceId: row["spaceId"],
            isFavorite: row["isFavorite"],
            preview: row["preview"],
            tags: NoteTags.tags(in: title + "\n" + taggedText),
            hasChecklist: row["hasChecklist"],
            hasTables: row["hasTables"],
            hasAttachments: row["hasAttachments"],
            isLocked: row["isLocked"],
            firstImageId: row["firstImageId"],
            shareRole: (row["shareRole"] as String?).flatMap(ShareRole.init(rawValue:))
        )
    }
}

/// Les étiquettes de toutes les notes, de la plus utilisée à la moins utilisée.
public struct TagCount: Sendable, Equatable, Hashable, Identifiable {
    public let tag: String
    public let count: Int
    public var id: String { tag }

    /// Les étiquettes à montrer en pastilles quand il y en a beaucoup (décision D82). Jusqu'à `threshold` étiquettes, toutes.
    /// Au-delà, les `limit` plus utilisées, plus celles déjà choisies, pour qu'un choix ne disparaisse jamais de l'écran.
    /// `hidden` est le nombre d'étiquettes qu'il reste à aller chercher dans la liste complète.
    public static func visible(
        from counts: [TagCount],
        selected: [String] = [],
        limit: Int = 8,
        threshold: Int = 12
    ) -> (shown: [TagCount], hidden: Int) {
        guard counts.count > threshold else { return (counts, 0) }
        var shown = Array(counts.prefix(limit))
        for tag in selected where !shown.contains(where: { $0.tag == tag }) {
            if let entry = counts.first(where: { $0.tag == tag }) { shown.append(entry) }
        }
        return (shown, counts.count - shown.count)
    }

    public static func counts(in items: [NoteListItem]) -> [TagCount] {
        var counts: [String: Int] = [:]
        for item in items { for tag in item.tags { counts[tag, default: 0] += 1 } }
        return counts
            .map { TagCount(tag: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag.localizedStandardCompare($1.tag) == .orderedAscending }
    }
}
