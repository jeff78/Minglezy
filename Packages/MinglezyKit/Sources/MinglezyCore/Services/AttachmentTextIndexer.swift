import Foundation
import GRDB

/// Lit le texte des images, des scans et des PDF ajoutés aux notes, pour que la recherche les trouve (décision D93).
///
/// Tout se passe sur l'appareil, en tâche de fond, un fichier à la fois. Le texte lu entre dans l'index de recherche dès qu'il
/// est écrit, donc la recherche s'enrichit au fil de la lecture. Un fichier lu n'est relu que s'il change.
public actor AttachmentTextIndexer {
    private let database: AppDatabase
    private let attachments: AttachmentStore

    public init(database: AppDatabase, attachments: AttachmentStore) {
        self.database = database
        self.attachments = attachments
    }

    /// Une pièce jointe dont le texte reste à lire.
    struct Pending: Sendable, Equatable {
        let id: UUID
        let noteId: UUID
        let mimeType: String
        let updatedAt: Date
    }

    /// Une note verrouillée, en SQL, pour la note `n` (D96).
    static let lockedNote = "substr(n.blocks, 1, \(NoteCipher.prefix.count)) = '\(NoteCipher.prefix)'"

    /// Les images et les PDF vivants dont le texte n'a jamais été lu, ou dont le fichier a changé depuis. Un dessin
    /// n'est pas dans la liste (décision D90), ni un fichier d'une note verrouillée : son texte ne doit être gardé nulle part (D129).
    static func pending(_ db: Database) throws -> [Pending] {
        try Row.fetchAll(
            db,
            sql: """
                SELECT a.id, a.noteId, a.mimeType, a.updatedAt
                FROM attachment a
                LEFT JOIN attachmentText t ON t.attachmentId = a.id
                LEFT JOIN note n ON n.id = a.noteId
                WHERE a.deletedAt IS NULL
                  AND NOT COALESCE(\(lockedNote), 0)
                  AND (a.mimeType LIKE 'image/%' OR a.mimeType = 'application/pdf')
                  AND (t.attachmentId IS NULL OR t.sourceUpdatedAt < a.updatedAt)
                ORDER BY a.createdAt DESC
                """
        ).map { Pending(id: $0["id"], noteId: $0["noteId"], mimeType: $0["mimeType"], updatedAt: $0["updatedAt"]) }
    }

    /// Lit tout ce qui reste à lire et renvoie le nombre de pièces jointes lues. Les fichiers qui ne sont pas encore sur
    /// l'appareil (reçus d'iCloud sans leur contenu) sont laissés pour une prochaine fois.
    @discardableResult
    public func indexPending() async -> Int {
        // Le texte lu avant qu'une note soit verrouillée, ici ou sur un autre appareil, est effacé (D129).
        try? await database.writer.write { db in try Self.forgetLockedText(db) }
        guard let pending = try? await database.reader.read({ try Self.pending($0) }) else { return 0 }
        var done = 0
        for item in pending {
            if Task.isCancelled { break }
            // Un fichier chiffré, arrivé avant la note verrouillée qui l'accompagne, n'est pas lu : il serait illisible.
            guard attachments.fileExists(id: item.id), !attachments.isSealed(id: item.id) else { continue }
            let url = attachments.fileURL(for: item.id)
            let text =
                if item.mimeType == "application/pdf" {
                    await TextRecognizer.text(inPDFAt: url)
                } else {
                    await TextRecognizer.text(inImageAt: url)
                }
            // Un fichier illisible est noté comme lu, sans texte : sans cela on le rouvrirait à chaque lancement.
            let record = AttachmentText(attachmentId: item.id, noteId: item.noteId, text: text ?? "", sourceUpdatedAt: item.updatedAt)
            do {
                try await database.writer.write { try record.save($0) }
                done += 1
            } catch {
                continue
            }
        }
        return done
    }

    /// Efface le texte des pièces jointes et des sons des notes verrouillées.
    static func forgetLockedText(_ db: Database) throws {
        try db.execute(
            sql: """
                DELETE FROM attachmentText
                WHERE noteId IN (SELECT n.id FROM note n WHERE \(lockedNote))
                   OR attachmentId IN (SELECT a.id FROM attachment a JOIN note n ON n.id = a.noteId WHERE \(lockedNote))
                """
        )
    }

    /// Relit dès que les pièces jointes changent (ajout, annotation d'un PDF, fichier reçu), sans fin tant que la tâche vit.
    /// Une note qui se verrouille, ici ou ailleurs, relance aussi la lecture, pour effacer son texte.
    public func run() async {
        let changes = ValueObservation
            .tracking { db in
                try Row.fetchOne(
                    db,
                    sql: """
                        SELECT COUNT(*) AS count, MAX(updatedAt) AS latest,
                               (SELECT COUNT(*) FROM note n WHERE \(Self.lockedNote)) AS locked
                        FROM attachment
                        WHERE deletedAt IS NULL AND (mimeType LIKE 'image/%' OR mimeType = 'application/pdf')
                        """
                )
                .map { "\($0["count"] as Int) \(($0["latest"] as String?) ?? "") \($0["locked"] as Int)" }
            }
            .removeDuplicates()
            .values(in: database.reader)
        do {
            for try await _ in changes {
                await indexPending()
            }
        } catch {}
    }
}
