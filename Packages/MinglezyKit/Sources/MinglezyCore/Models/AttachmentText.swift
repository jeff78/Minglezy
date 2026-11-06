import Foundation
import GRDB

/// Le texte lu dans une pièce jointe (image, scan, PDF), gardé pour la recherche (décision D93).
///
/// Ce texte se recalcule à partir du fichier : il est **local à l'appareil et ne voyage jamais** vers iCloud. Chaque iPhone
/// lit les fichiers qu'il a.
public struct AttachmentText: Codable, Sendable, Equatable {
    public var attachmentId: UUID
    public var noteId: UUID
    /// Le texte lu. Vide quand le fichier n'en contient pas : on sait alors qu'il a déjà été lu.
    public var text: String
    /// La date de la pièce jointe au moment de la lecture. Une date plus récente dit que le fichier a changé (un PDF annoté).
    public var sourceUpdatedAt: Date

    public init(attachmentId: UUID, noteId: UUID, text: String, sourceUpdatedAt: Date) {
        self.attachmentId = attachmentId
        self.noteId = noteId
        self.text = text
        self.sourceUpdatedAt = sourceUpdatedAt
    }
}

extension AttachmentText: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "attachmentText"
}
