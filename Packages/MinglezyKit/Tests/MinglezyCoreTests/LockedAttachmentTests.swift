import CoreGraphics
import CryptoKit
import Foundation
import GRDB
import ImageIO
import Testing

@testable import MinglezyCore

/// Les fichiers joints aux notes verrouillées (décision D129, jalon 4 de D95).
private let secret = Data("Relevé de compte 4821 : 12 500 euros".utf8)

private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
}

private func temporaryFile(_ content: Data, ext: String = "pdf") throws -> URL {
    let directory = temporaryDirectory()
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: "piece.\(ext)")
    try content.write(to: url)
    return url
}

private func contains(_ haystack: Data, _ needle: Data) -> Bool {
    haystack.range(of: needle) != nil
}

@Suite("Chiffrement des fichiers")
struct AttachmentCipherTests {
    let key = SymmetricKey(size: .bits256)

    @Test("Un fichier de plusieurs morceaux se relit à l'identique, sans rien de lisible une fois chiffré", arguments: [0, 1, 15, 16, 17, 64, 100])
    func fileRoundTrip(length: Int) throws {
        let content = Data((0..<length).map { UInt8($0 % 251) }) + (length >= 16 ? secret : Data())
        let source = try temporaryFile(content)
        let sealed = source.deletingLastPathComponent().appending(path: "chiffre")
        let opened = source.deletingLastPathComponent().appending(path: "ouvert")

        try AttachmentCipher.seal(fileAt: source, to: sealed, key: key, chunkSize: 16)
        let raw = try Data(contentsOf: sealed)
        #expect(AttachmentCipher.isSealed(fileAt: sealed))
        #expect(!AttachmentCipher.isSealed(fileAt: source))
        #expect(!contains(raw, Data("4821".utf8)))
        #expect(AttachmentCipher.keyFingerprint(ofFileAt: sealed) == AttachmentCipher.fingerprint(of: key))

        try AttachmentCipher.open(fileAt: sealed, to: opened, key: key)
        #expect(try Data(contentsOf: opened) == content)
        // Le même contenu, chiffré en mémoire, se relit aussi.
        #expect(try AttachmentCipher.open(raw, key: key) == content)
        #expect(try AttachmentCipher.open(AttachmentCipher.seal(content, key: key, chunkSize: 16), key: key) == content)
    }

    @Test("Une autre clé, un morceau retiré ou deux morceaux échangés empêchent la lecture")
    func tampering() throws {
        let sealed = try AttachmentCipher.seal(secret, key: key, chunkSize: 8)
        #expect(throws: AttachmentCipher.Failure.unreadable) { try AttachmentCipher.open(sealed, key: SymmetricKey(size: .bits256)) }

        let chunk = 8 + 28
        let header = AttachmentCipher.headerLength
        // Le dernier morceau retiré : le fichier se termine sur un morceau qui n'est pas marqué comme le dernier.
        let truncated = sealed.prefix(header + chunk * 2)
        #expect(throws: AttachmentCipher.Failure.unreadable) { try AttachmentCipher.open(Data(truncated), key: key) }

        var swapped = Data(sealed.prefix(header))
        swapped.append(sealed[(header + chunk)..<(header + chunk * 2)])
        swapped.append(sealed[header..<(header + chunk)])
        swapped.append(sealed[(header + chunk * 2)...])
        #expect(throws: AttachmentCipher.Failure.unreadable) { try AttachmentCipher.open(swapped, key: key) }

        #expect(throws: AttachmentCipher.Failure.notSealed) { try AttachmentCipher.open(secret, key: key) }
    }

    @Test("Le fichier choisit sa clé par son empreinte")
    func keyByFingerprint() throws {
        let other = SymmetricKey(size: .bits256)
        let source = try temporaryFile(secret)
        let sealed = source.deletingLastPathComponent().appending(path: "chiffre")
        try AttachmentCipher.seal(fileAt: source, to: sealed, key: key)
        let found = try #require(AttachmentCipher.key(opening: sealed, among: [other, key]))
        #expect(AttachmentCipher.fingerprint(of: found) == AttachmentCipher.fingerprint(of: key))
        #expect(AttachmentCipher.key(opening: sealed, among: [other]) == nil)
        #expect(AttachmentCipher.key(opening: source, among: [key]) == nil)
    }
}

@Suite("Magasin des fichiers chiffrés")
struct SealedAttachmentStoreTests {
    let key = SymmetricKey(size: .bits256)

    @Test("Un fichier écrit chiffré ne se lit qu'avec la clé ouverte")
    func writeSealed() throws {
        let store = AttachmentStore(directory: temporaryDirectory())
        let id = UUID()
        try store.write(secret, id: id, sealedWith: key)

        #expect(store.isSealed(id: id))
        #expect(!contains(try Data(contentsOf: store.fileURL(for: id)), Data("4821".utf8)))
        #expect(store.data(for: id) == nil)
        #expect(store.readableURL(for: id) == nil)

        store.setOpenKeys([key])
        #expect(store.data(for: id) == secret)
        let readable = try #require(store.readableURL(for: id))
        #expect(readable != store.fileURL(for: id))
        #expect(try Data(contentsOf: readable) == secret)
        // La copie lisible sert de nouveau sans déchiffrer.
        #expect(store.readableURL(for: id) == readable)
    }

    @Test("Verrouiller efface les copies lisibles")
    func lockingForgetsCopies() throws {
        let store = AttachmentStore(directory: temporaryDirectory())
        let id = UUID()
        try store.write(secret, id: id, fileExtension: "pdf", sealedWith: key)
        store.setOpenKeys([key])
        let readable = try #require(store.readableURL(for: id))
        #expect(FileManager.default.fileExists(atPath: readable.path(percentEncoded: false)))

        store.setOpenKeys([])
        #expect(!FileManager.default.fileExists(atPath: readable.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: store.openedDirectory.path(percentEncoded: false)))
    }

    @Test("Un fichier en clair se lit sans clé, à son adresse")
    func clearFile() throws {
        let store = AttachmentStore(directory: temporaryDirectory())
        let id = UUID()
        try store.write(secret, id: id)
        #expect(!store.isSealed(id: id))
        #expect(store.data(for: id) == secret)
        #expect(store.readableURL(for: id) == store.fileURL(for: id))
    }

    @Test("Chiffrer puis remettre en clair rend le fichier d'origine")
    func sealAndUnseal() throws {
        let store = AttachmentStore(directory: temporaryDirectory())
        let id = UUID()
        try store.adopt(fileAt: try temporaryFile(secret), id: id, fileExtension: "pdf", move: false)
        #expect(try store.seal(id: id, with: key))
        #expect(try !store.seal(id: id, with: key))
        #expect(store.isSealed(id: id))
        #expect(store.fileName(for: id) == "\(id.uuidString).pdf")

        #expect(throws: AttachmentCipher.Failure.noKey) { try store.unseal(id: id) }
        #expect(try store.unseal(id: id, extraKey: key))
        #expect(!store.isSealed(id: id))
        #expect(try Data(contentsOf: store.fileURL(for: id)) == secret)
    }

    @Test("Un fichier adopté avec une clé n'existe jamais en clair dans le magasin")
    func adoptSealed() throws {
        let store = AttachmentStore(directory: temporaryDirectory())
        let source = try temporaryFile(secret, ext: "mov")
        let id = UUID()
        try store.adopt(fileAt: source, id: id, fileExtension: "mov", move: true, sealedWith: key)
        #expect(store.isSealed(id: id))
        #expect(!FileManager.default.fileExists(atPath: source.path(percentEncoded: false)))
        store.setOpenKeys([key])
        #expect(store.data(for: id) == secret)
    }

    @Test("Remplacer un fichier chiffré le garde chiffré, et sans clé ouverte rien n'est écrit en clair")
    func rewriteKeepsSealing() throws {
        let store = AttachmentStore(directory: temporaryDirectory())
        let id = UUID()
        try store.write(Data("premier".utf8), id: id, fileExtension: "pdf", sealedWith: key)

        #expect(throws: AttachmentCipher.Failure.noKey) { try store.write(secret, id: id, fileExtension: "pdf") }
        #expect(throws: AttachmentCipher.Failure.noKey) { try store.replaceContents(of: id, withFileAt: try temporaryFile(secret)) }

        store.setOpenKeys([key])
        try store.write(secret, id: id, fileExtension: "pdf")
        #expect(store.isSealed(id: id))
        #expect(store.data(for: id) == secret)

        let annotated = Data("PDF annoté 4821".utf8)
        try store.replaceContents(of: id, withFileAt: try temporaryFile(annotated))
        #expect(store.isSealed(id: id))
        #expect(store.data(for: id) == annotated)
        #expect(try Data(contentsOf: #require(store.readableURL(for: id))) == annotated)
    }
}

@Suite("Pièces jointes d'une note verrouillée")
struct LockedNoteAttachmentTests {
    let key = SymmetricKey(size: .bits256)

    /// Une note avec une image et un PDF, et le texte lu dans les deux.
    private func noteWithFiles(_ services: AppServices) async throws -> (Note, UUID, UUID) {
        var note = Note(title: "Banque")
        let image = try #require(try await services.notes.addImage(sampleImage(), noteId: note.id))
        let pdf = try #require(try await services.notes.addAttachment(fileAt: try temporaryFile(secret), noteId: note.id))
        note.setBlocks([NoteBlock(kind: .image, attachmentId: image), pdf.block])
        try await services.notes.save(note)
        let noteId = note.id
        try await services.database.writer.write { db in
            try AttachmentText(attachmentId: image, noteId: noteId, text: "facture 4821", sourceUpdatedAt: .now).save(db)
            try AttachmentText(attachmentId: pdf.id, noteId: noteId, text: "relevé 4821", sourceUpdatedAt: .now).save(db)
        }
        return (note, image, pdf.id)
    }

    @Test("Protéger une note chiffre tous ses fichiers, les renvoie vers iCloud et efface leur texte")
    func protect() async throws {
        let services = try AppServices.inMemory()
        let (note, image, pdf) = try await noteWithFiles(services)
        // Une pièce jointe retirée de la note (on peut annuler) est chiffrée aussi.
        let removed = try #require(try await services.notes.addImage(sampleImage(), noteId: note.id))
        let before = try await services.database.reader.read { try Attachment.fetchOne($0, key: pdf) }
        try await Task.sleep(for: .milliseconds(5))

        let count = try await services.notes.protectAttachments(ofNote: note.id, with: key)
        #expect(count == 3)
        for id in [image, pdf, removed] { #expect(services.attachments.isSealed(id: id)) }
        let after = try await services.database.reader.read { try Attachment.fetchOne($0, key: pdf) }
        #expect(try #require(after?.updatedAt) > #require(before?.updatedAt))
        let texts = try await services.database.reader.read { try AttachmentText.fetchCount($0) }
        #expect(texts == 0)
        #expect(try await services.search.search("4821").isEmpty)

        // Une deuxième fois, rien à faire.
        #expect(try await services.notes.protectAttachments(ofNote: note.id, with: key) == 0)
    }

    @Test("Retirer le verrou remet les fichiers en clair")
    func release() async throws {
        let services = try AppServices.inMemory()
        let (note, image, pdf) = try await noteWithFiles(services)
        try await services.notes.protectAttachments(ofNote: note.id, with: key)

        #expect(try await services.notes.releaseAttachments(ofNote: note.id) == 0)
        #expect(try await services.notes.releaseAttachments(ofNote: note.id, key: key) == 2)
        #expect(!services.attachments.isSealed(id: image))
        #expect(services.attachments.data(for: pdf) == secret)
    }

    @Test("Les fichiers d'une autre note ne sont pas touchés")
    func otherNotesUntouched() async throws {
        let services = try AppServices.inMemory()
        let (note, _, _) = try await noteWithFiles(services)
        let (other, otherImage, _) = try await noteWithFiles(services)
        try await services.notes.protectAttachments(ofNote: note.id, with: key)
        #expect(!services.attachments.isSealed(id: otherImage))
        let texts = try await services.database.reader.read {
            try AttachmentText.filter(Column("noteId") == other.id).fetchCount($0)
        }
        #expect(texts == 2)
    }

    @Test("Le texte des fichiers d'une note verrouillée n'est ni lu ni gardé")
    func indexerSkipsLockedNotes() async throws {
        let services = try AppServices.inMemory()
        let (note, image, _) = try await noteWithFiles(services)
        // La note se verrouille ailleurs : ici, le texte lu avant reste, et ses fichiers ne sont pas encore chiffrés.
        try await services.notes.save(try note.sealed(with: key))
        let pending = try await services.database.writer.write { db in
            try db.execute(sql: "DELETE FROM attachmentText")
            return try AttachmentTextIndexer.pending(db)
        }
        #expect(pending.isEmpty)

        try await services.database.writer.write { db in
            try AttachmentText(attachmentId: image, noteId: note.id, text: "facture 4821", sourceUpdatedAt: .now).save(db)
        }
        await services.attachmentText.indexPending()
        #expect(try await services.database.reader.read { try AttachmentText.fetchCount($0) } == 0)
    }

    @Test("Le mot de passe donne ses clés au magasin, et le verrouillage les reprend")
    func serviceSharesKeys() async throws {
        let services = try AppServices.inMemory()
        try await services.noteLock.createPassword("mot de passe sûr")
        let noteKey = try #require(services.noteLock.key)
        let id = UUID()
        try services.attachments.write(secret, id: id, sealedWith: noteKey)
        #expect(services.attachments.data(for: id) == secret)

        services.noteLock.lock()
        #expect(services.attachments.data(for: id) == nil)

        try await services.noteLock.unlock(password: "mot de passe sûr")
        #expect(services.attachments.data(for: id) == secret)
    }

    @Test("Une image ajoutée à une note verrouillée est chiffrée dès son écriture")
    func addSealedImage() async throws {
        let services = try AppServices.inMemory()
        let note = Note(title: "Coffre")
        let image = try #require(try await services.notes.addImage(sampleImage(), noteId: note.id, sealedWith: key))
        #expect(services.attachments.isSealed(id: image))
        let drawing = try await services.notes.addDrawing(Data("trait".utf8), noteId: note.id, sealedWith: key)
        #expect(services.attachments.isSealed(id: drawing))
        let file = try #require(
            try await services.notes.addAttachment(fileAt: try temporaryFile(secret, ext: "m4a"), noteId: note.id, sealedWith: key)
        )
        #expect(services.attachments.isSealed(id: file.id))
    }

    @Test("L'export d'une note ouverte sort ses fichiers déchiffrés")
    func exportDecrypts() async throws {
        let services = try AppServices.inMemory()
        try await services.noteLock.createPassword("mot de passe sûr")
        let noteKey = try #require(services.noteLock.key)
        let (note, _, pdf) = try await noteWithFiles(services)
        try await services.notes.protectAttachments(ofNote: note.id, with: noteKey)
        #expect(services.attachments.isSealed(id: pdf))

        let archive = try await services.export.makeNoteMarkdown(note)
        #expect(archive.pathExtension == "zip")
        // Un fichier resté chiffré serait copié tel quel dans l'archive, avec son en-tête.
        #expect(!contains(try Data(contentsOf: archive), AttachmentCipher.magic))
    }
}

private func sampleImage() -> Data {
    let renderer = CGContext(
        data: nil,
        width: 4,
        height: 4,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    renderer.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    renderer.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
    let image = renderer.makeImage()!
    let data = NSMutableData()
    let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, image, nil)
    CGImageDestinationFinalize(destination)
    return data as Data
}
