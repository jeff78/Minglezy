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
    /// La tâche que cette case à cocher représente (décision D58). La tâche fait foi pour l'état fait ou à faire :
    /// `isChecked` n'en garde qu'une copie pour l'export et pour une tâche qui n'est pas encore arrivée.
    public var taskId: UUID?

    public init(
        kind: Kind = .paragraph,
        text: String = "",
        isChecked: Bool = false,
        attachmentId: UUID? = nil,
        taskId: UUID? = nil
    ) {
        self.kind = kind
        self.text = text
        self.isChecked = isChecked
        self.attachmentId = attachmentId
        self.taskId = taskId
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
        case taskId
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
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        if !text.isEmpty { try container.encode(text, forKey: .text) }
        if isChecked { try container.encode(true, forKey: .checked) }
        try container.encodeIfPresent(attachmentId, forKey: .attachmentId)
        try container.encodeIfPresent(taskId, forKey: .taskId)
    }
}
