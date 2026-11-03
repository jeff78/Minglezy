import Foundation

/// Un bloc du contenu d'une note : un paragraphe, un intertitre, une puce,
/// une case à cocher ou une image. Une note est une liste ordonnée de blocs,
/// stockée en JSON dans la colonne `note.blocks`.
public struct NoteBlock: Codable, Sendable, Equatable, Hashable {
    public enum Kind: String, Codable, Sendable {
        case paragraph
        case heading
        case bullet
        case checkbox
        case image
    }

    public var kind: Kind
    public var text: String
    public var isChecked: Bool
    /// Identifiant de la pièce jointe, pour les blocs image.
    public var attachmentId: UUID?

    public init(kind: Kind = .paragraph, text: String = "", isChecked: Bool = false, attachmentId: UUID? = nil) {
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.attachmentId = attachmentId
    }

    /// Un bloc vide, sauf une image, ne compte pas comme du contenu.
    public var isBlank: Bool {
        kind != .image && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case text
        case checked
        case attachmentId
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Un genre inconnu (venant d'une version plus récente de l'app) devient un paragraphe.
        let rawKind = try container.decodeIfPresent(String.self, forKey: .kind) ?? Kind.paragraph.rawValue
        kind = Kind(rawValue: rawKind) ?? .paragraph
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
        isChecked = try container.decodeIfPresent(Bool.self, forKey: .checked) ?? false
        attachmentId = try container.decodeIfPresent(UUID.self, forKey: .attachmentId)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        if !text.isEmpty { try container.encode(text, forKey: .text) }
        if isChecked { try container.encode(true, forKey: .checked) }
        try container.encodeIfPresent(attachmentId, forKey: .attachmentId)
    }
}
