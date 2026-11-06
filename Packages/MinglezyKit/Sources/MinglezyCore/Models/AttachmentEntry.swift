import Foundation
import GRDB

/// Les rubriques où l'on retrouve les pièces jointes de toutes les notes (décision D92).
public enum AttachmentGroup: String, CaseIterable, Sendable, Identifiable {
    case media, drawings, documents, audio, links, places

    public var id: String { rawValue }

    /// La rubrique d'un genre de bloc, `nil` si le bloc n'est pas une pièce jointe.
    public init?(kind: NoteBlock.Kind) {
        switch kind {
        case .image, .video: self = .media
        case .drawing: self = .drawings
        case .file: self = .documents
        case .audio: self = .audio
        case .link: self = .links
        case .place: self = .places
        default: return nil
        }
    }
}

/// Une pièce jointe vue depuis la liste de toutes les pièces jointes : ce qu'il faut pour la montrer et pour ouvrir sa note.
public struct AttachmentEntry: Sendable, Identifiable, Equatable, Hashable {
    /// L'identifiant de la pièce jointe, ou la note et la place du bloc pour un lien ou un lieu, qui n'ont pas de fichier.
    public let id: String
    public let group: AttachmentGroup
    public let kind: NoteBlock.Kind
    /// Le fichier de la pièce jointe, `nil` pour un lien ou un lieu.
    public let attachmentId: UUID?
    /// Son nom, le titre d'un lien ou le nom d'un lieu. Vide pour une image ou un dessin.
    public let name: String
    public let url: String?
    public let noteId: UUID
    public let noteTitle: String?
    /// La date de dernière modification de la note, qui sert à ranger les plus récentes d'abord.
    public let date: Date

    /// Les pièces jointes des blocs d'une note.
    static func entries(in blocks: [NoteBlock], noteId: UUID, noteTitle: String?, date: Date) -> [AttachmentEntry] {
        blocks.enumerated().compactMap { index, block in
            guard let group = AttachmentGroup(kind: block.kind) else { return nil }
            if block.kind.hasAttachmentFile, block.attachmentId == nil { return nil }
            return AttachmentEntry(
                id: block.attachmentId?.uuidString ?? "\(noteId.uuidString)-\(index)",
                group: group,
                kind: block.kind,
                attachmentId: block.attachmentId,
                name: block.text,
                url: block.url,
                noteId: noteId,
                noteTitle: noteTitle,
                date: date
            )
        }
    }

    /// Les notes vivantes qui contiennent au moins un bloc de pièce jointe, avec leurs blocs.
    static let query = """
        SELECT id, title, substr(plainText, 1, \(NoteListItem.previewLength)) AS preview, updatedAt, blocks
        FROM note
        WHERE deletedAt IS NULL AND (\(hasAttachmentBlock))
        """

    private static let hasAttachmentBlock = NoteBlock.Kind.attachmentKinds
        .map { "instr(blocks, '\"kind\":\"\($0.rawValue)\"') > 0" }
        .joined(separator: " OR ")

    /// Toutes les pièces jointes des notes vivantes, les plus récentes d'abord. Une note a ses pièces jointes dans l'ordre du texte.
    static func all(_ db: Database) throws -> [AttachmentEntry] {
        let found = try Row.fetchAll(db, sql: query).flatMap { row -> [AttachmentEntry] in
            let title: String = row["title"]
            let preview: String = row["preview"]
            let blocks: String = row["blocks"]
            return entries(
                in: NoteContent.decode(blocks),
                noteId: row["id"],
                noteTitle: NoteContent.suggestedTitle(title: title, plainText: preview),
                date: row["updatedAt"]
            )
        }
        // Le rang d'origine départage deux pièces jointes de la même note : l'ordre du tri ne doit pas dépendre du hasard.
        return found.enumerated()
            .sorted { $0.element.date != $1.element.date ? $0.element.date > $1.element.date : $0.offset < $1.offset }
            .map(\.element)
    }
}

extension NoteRepository {
    /// Toutes les pièces jointes des notes vivantes. La liste se met à jour à chaque changement de la base.
    public func observeAttachmentEntries() -> AsyncValueObservation<[AttachmentEntry]> {
        ValueObservation
            .tracking { db in try AttachmentEntry.all(db) }
            .values(in: database.reader)
    }
}
