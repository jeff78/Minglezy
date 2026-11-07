import Foundation
import GRDB

/// Les transcriptions des sons d'une note (décision D119). Elles sont gardées comme le texte lu dans les images (D93) : une table locale,
/// cherchable, qui ne voyage pas vers iCloud et ne sort pas dans l'export. Pour la garder avec la note, on l'insère dans la note.
extension NoteRepository {
    /// La transcription d'un son, ou `nil` s'il n'en a pas encore.
    public func transcript(attachmentId: UUID) async throws -> String? {
        try await database.reader.read { db in
            try AttachmentText.fetchOne(db, key: attachmentId)?.text
        }
    }

    /// Suit la transcription d'un son.
    public func observeTranscript(attachmentId: UUID) -> AsyncValueObservation<String?> {
        ValueObservation
            .tracking { db in try AttachmentText.fetchOne(db, key: attachmentId)?.text }
            .removeDuplicates()
            .values(in: database.reader)
    }

    /// Garde la transcription d'un son. Refusée pour une note verrouillée (`QuickNoteError.locked`) : ses pièces jointes ne sont pas
    /// chiffrées (D95), son texte ne doit pas se retrouver en clair dans la recherche. Refusée pour un son qui n'existe plus.
    public func saveTranscript(_ text: String, attachmentId: UUID) async throws {
        try await database.writer.write { db in
            guard let attachment = try Attachment.fetchOne(db, key: attachmentId), attachment.deletedAt == nil else {
                throw QuickNoteError.notFound
            }
            if let note = try Note.fetchOne(db, key: attachment.noteId), note.isLocked { throw QuickNoteError.locked }
            let record = AttachmentText(
                attachmentId: attachmentId, noteId: attachment.noteId,
                text: text.trimmingCharacters(in: .whitespacesAndNewlines), sourceUpdatedAt: attachment.updatedAt
            )
            try record.save(db)
        }
    }

    /// Efface la transcription d'un son.
    public func deleteTranscript(attachmentId: UUID) async throws {
        try await database.writer.write { db in
            _ = try AttachmentText.deleteOne(db, key: attachmentId)
        }
    }
}
