import CryptoKit
import Foundation
import GRDB
import UniformTypeIdentifiers

/// Les pièces jointes d'une note : photos, vidéos, sons, fichiers (décision D84).
extension NoteRepository {
    /// Crée une note qui contient un fichier reçu d'une autre app (feuille de partage, « Ouvrir dans »). Le fichier est copié,
    /// l'original n'est pas touché. `nil` si le fichier n'a pas pu être lu : aucune note n'est alors gardée.
    @concurrent
    public func createNote(importing url: URL, spaceId: UUID? = nil) async throws -> Note? {
        var note = Note(spaceId: spaceId)
        guard let imported = try await addAttachment(fileAt: url, noteId: note.id) else { return nil }
        note.setBlocks([imported.block, NoteBlock(kind: .paragraph)])
        try await save(note)
        return note
    }

    /// Range un fichier dans les pièces jointes de la note et dit quel bloc le montrera. Une image est réduite comme toutes les
    /// autres (décision D12), une vidéo, un son ou un autre fichier est gardé tel quel, sous son extension d'origine.
    /// - Parameters:
    ///   - name: le nom montré dans la note, celui du fichier à défaut.
    ///   - move: déplace le fichier au lieu de le copier. Pour un fichier temporaire, un enregistrement ou une copie du système.
    ///   - key: la clé d'une note verrouillée : le fichier est chiffré en entrant dans le magasin (D129).
    /// - Returns: `nil` si le fichier n'a pas pu être lu.
    @concurrent
    public func addAttachment(
        fileAt url: URL,
        name: String? = nil,
        noteId: UUID,
        move: Bool = false,
        sealedWith key: SymmetricKey? = nil
    ) async throws -> ImportedAttachment? {
        let type = UTType(filenameExtension: url.pathExtension)
        let displayName = name?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? url.lastPathComponent

        if type?.conforms(to: .image) == true, let data = try? Data(contentsOf: url),
            let id = try await addImage(data, noteId: noteId, sealedWith: key)
        {
            if move { try? FileManager.default.removeItem(at: url) }
            return ImportedAttachment(id: id, kind: .image, name: "")
        }

        let kind: NoteBlock.Kind
        if type?.conforms(to: .movie) == true {
            kind = .video
        } else if type?.conforms(to: .audio) == true {
            kind = .audio
        } else {
            kind = .file
        }
        let id = UUID()
        let fileExtension = AttachmentStore.sanitizedExtension(url.pathExtension)
        try attachments.adopt(fileAt: url, id: id, fileExtension: fileExtension, move: move, sealedWith: key)
        let record = Attachment(
            id: id,
            noteId: noteId,
            localFileName: attachments.fileName(for: id),
            mimeType: type?.preferredMIMEType ?? "application/octet-stream"
        )
        try await database.writer.write { db in
            try record.insert(db)
        }
        return ImportedAttachment(id: id, kind: kind, name: displayName)
    }
}

/// Les dessins (décision D86).
extension NoteRepository {
    /// Range un nouveau dessin dans les pièces jointes de la note et renvoie son identifiant.
    @concurrent
    public func addDrawing(_ data: Data, noteId: UUID, sealedWith key: SymmetricKey? = nil) async throws -> UUID {
        let id = UUID()
        try attachments.write(data, id: id, fileExtension: DrawingRenderer.fileExtension, sealedWith: key)
        let record = Attachment(
            id: id,
            noteId: noteId,
            localFileName: attachments.fileName(for: id),
            mimeType: DrawingRenderer.mimeType
        )
        try await database.writer.write { db in
            try record.insert(db)
        }
        return id
    }

    /// Remplace le contenu d'un dessin déjà dans la note : même identifiant, même bloc. La date de la pièce jointe change,
    /// ce qui l'envoie de nouveau vers iCloud.
    @concurrent
    public func updateDrawing(_ data: Data, id: UUID, sealedWith key: SymmetricKey? = nil, now: Date = .now) async throws {
        try attachments.write(data, id: id, fileExtension: DrawingRenderer.fileExtension, sealedWith: key)
        try await database.writer.write { db in
            _ = try Attachment.filter(key: id).updateAll(db, Column("updatedAt").set(to: now))
        }
    }
}

/// Les pièces jointes dont le fichier est repris sur place : un PDF annoté (décision D87).
extension NoteRepository {
    /// Dit que le fichier d'une pièce jointe a changé : sa date change, ce qui l'envoie de nouveau vers iCloud.
    @concurrent
    public func markAttachmentUpdated(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ = try Attachment.filter(key: id).updateAll(db, Column("updatedAt").set(to: now))
        }
    }
}

/// Une pièce jointe qui vient d'être rangée : son identifiant, le genre de bloc qui la montre et son nom.
public struct ImportedAttachment: Sendable, Equatable {
    public let id: UUID
    public let kind: NoteBlock.Kind
    public let name: String

    public init(id: UUID, kind: NoteBlock.Kind, name: String) {
        self.id = id
        self.kind = kind
        self.name = name
    }

    /// Le bloc à insérer dans la note.
    public var block: NoteBlock {
        NoteBlock(kind: kind, text: name, attachmentId: id)
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
