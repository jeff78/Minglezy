import CryptoKit
import Foundation
import GRDB

/// Les pièces jointes d'une note verrouillée (décision D129, jalon 4 de D95).
extension NoteRepository {
    /// Chiffre les fichiers de la note qui sont encore en clair, et efface le texte lu dans ses images, ses PDF et ses sons.
    ///
    /// Tous les fichiers de la note sont pris, y compris ceux d'un bloc retiré (on peut annuler) ou à la corbeille. Un fichier
    /// chiffré a une nouvelle date : il repart vers iCloud, chiffré, et remplace la version en clair déjà envoyée.
    /// - Returns: le nombre de fichiers qui viennent d'être chiffrés.
    @concurrent
    @discardableResult
    public func protectAttachments(ofNote noteId: UUID, with key: SymmetricKey, now: Date = .now) async throws -> Int {
        let (ids, hasText) = try await database.reader.read { db in
            let ids = try UUID.fetchAll(db, sql: "SELECT id FROM attachment WHERE noteId = ?", arguments: [noteId])
            let hasText = try Bool.fetchOne(db, sql: Self.lockedTextExists, arguments: [noteId, noteId]) ?? false
            return (ids, hasText)
        }
        let sealed = ids.filter { (try? attachments.seal(id: $0, with: key)) == true }
        guard hasText || !sealed.isEmpty else { return 0 }
        try await database.writer.write { db in
            try db.execute(sql: Self.deleteLockedText, arguments: [noteId, noteId])
            if !sealed.isEmpty {
                _ = try Attachment.filter(sealed.contains(Column("id"))).updateAll(db, Column("updatedAt").set(to: now))
            }
        }
        // Le texte lu dans les images vient d'être effacé : il ne reste pas dans le journal de la base (D180).
        if hasText { await database.eraseJournal() }
        return sealed.count
    }

    /// Remet en clair les fichiers de la note après le retrait de son verrou, avec les clés ouvertes. Un fichier qu'aucune clé ouverte
    /// n'ouvre reste chiffré. `key` est la clé de la note, essayée en plus : les notes peuvent s'être reverrouillées entre-temps. Le texte des images et des PDF sera relu par `AttachmentTextIndexer`.
    /// - Returns: le nombre de fichiers remis en clair.
    @concurrent
    @discardableResult
    public func releaseAttachments(ofNote noteId: UUID, key: SymmetricKey? = nil, now: Date = .now) async throws -> Int {
        let ids = try await database.reader.read { db in
            try UUID.fetchAll(db, sql: "SELECT id FROM attachment WHERE noteId = ?", arguments: [noteId])
        }
        let opened = ids.filter { (try? attachments.unseal(id: $0, extraKey: key)) == true }
        guard !opened.isEmpty else { return 0 }
        try await database.writer.write { db in
            _ = try Attachment.filter(opened.contains(Column("id"))).updateAll(db, Column("updatedAt").set(to: now))
        }
        return opened.count
    }

    private static let lockedTextExists = """
        SELECT EXISTS (
            SELECT 1 FROM attachmentText
            WHERE noteId = ? OR attachmentId IN (SELECT id FROM attachment WHERE noteId = ?)
        )
        """

    private static let deleteLockedText = """
        DELETE FROM attachmentText
        WHERE noteId = ? OR attachmentId IN (SELECT id FROM attachment WHERE noteId = ?)
        """
}
