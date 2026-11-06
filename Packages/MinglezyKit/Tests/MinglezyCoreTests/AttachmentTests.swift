import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import MinglezyCore

/// Un dossier temporaire qui disparaît avec le test.
private func scratchDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func write(_ text: String, named name: String, in directory: URL) throws -> URL {
    let url = directory.appending(path: name)
    try Data(text.utf8).write(to: url)
    return url
}

private func pngData(side: Int = 40) throws -> Data {
    let context = try #require(
        CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    )
    context.setFillColor(CGColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))
    let image = try #require(context.makeImage())
    let output = NSMutableData()
    let destination = try #require(CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
    return output as Data
}

@Suite("Magasin des pièces jointes")
struct AttachmentStoreTests {
    @Test("Un fichier garde son extension et se retrouve par son seul identifiant")
    func extensionIsRemembered() throws {
        let directory = try scratchDirectory()
        let store = AttachmentStore(directory: directory)
        let id = UUID()
        try store.write(Data("pdf".utf8), id: id, fileExtension: "PDF")

        #expect(store.fileName(for: id) == "\(id.uuidString).pdf")
        #expect(store.fileExtension(for: id) == "pdf")
        // Un autre magasin sur le même dossier, par exemple après un redémarrage, le retrouve sans base.
        let reopened = AttachmentStore(directory: directory)
        #expect(reopened.fileName(for: id) == "\(id.uuidString).pdf")
        #expect(reopened.data(for: id) == Data("pdf".utf8))
    }

    @Test("Une image reste en JPEG par défaut, et un fichier inconnu aussi")
    func defaultsToJPEG() throws {
        let store = AttachmentStore(directory: try scratchDirectory())
        let id = UUID()
        #expect(store.fileName(for: id) == "\(id.uuidString).jpg")
        #expect(!store.fileExists(id: id))
        try store.write(Data("x".utf8), id: id)
        #expect(store.fileName(for: id) == "\(id.uuidString).jpg")
    }

    @Test("Changer d'extension retire l'ancien fichier")
    func changingExtensionRemovesOldFile() throws {
        let directory = try scratchDirectory()
        let store = AttachmentStore(directory: directory)
        let id = UUID()
        try store.write(Data("a".utf8), id: id, fileExtension: "txt")
        try store.write(Data("b".utf8), id: id, fileExtension: "md")
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).count == 1)
        #expect(store.data(for: id) == Data("b".utf8))
    }

    @Test("Remplacer le contenu garde l'identifiant, l'extension et un seul fichier")
    func replaceContentsKeepsIdentity() throws {
        let directory = try scratchDirectory()
        let store = AttachmentStore(directory: directory)
        let id = UUID()
        try store.write(Data("avant".utf8), id: id, fileExtension: "pdf")
        let source = try write("après", named: "annoté.pdf", in: try scratchDirectory())

        try store.replaceContents(of: id, withFileAt: source)

        #expect(store.data(for: id) == Data("après".utf8))
        #expect(store.fileName(for: id) == "\(id.uuidString).pdf")
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()) == ["\(id.uuidString).pdf"])
        // La source n'est pas déplacée, et un autre magasin retrouve le fichier.
        #expect(FileManager.default.fileExists(atPath: source.path(percentEncoded: false)))
        #expect(AttachmentStore(directory: directory).data(for: id) == Data("après".utf8))
    }

    @Test("Remplacer le contenu d'un fichier inconnu échoue sans rien créer")
    func replaceContentsOfUnknownFileFails() throws {
        let directory = try scratchDirectory()
        let store = AttachmentStore(directory: directory)
        let source = try write("x", named: "a.pdf", in: try scratchDirectory())
        #expect(throws: (any Error).self) { try store.replaceContents(of: UUID(), withFileAt: source) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).isEmpty)
    }

    @Test("Une source illisible laisse l'ancien fichier intact")
    func failedReplaceKeepsOldFile() throws {
        let directory = try scratchDirectory()
        let store = AttachmentStore(directory: directory)
        let id = UUID()
        try store.write(Data("avant".utf8), id: id, fileExtension: "pdf")
        let missing = directory.appending(path: "absent.pdf")

        #expect(throws: (any Error).self) { try store.replaceContents(of: id, withFileAt: missing) }

        #expect(store.data(for: id) == Data("avant".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).count == 1)
    }

    @Test("Marquer une pièce jointe comme changée change sa date, pas sa création")
    func markAttachmentUpdated() async throws {
        let services = try AppServices.inMemory()
        let source = try write("%PDF", named: "a.pdf", in: try scratchDirectory())
        let imported = try #require(try await services.notes.addAttachment(fileAt: source, noteId: UUID()))
        let before = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: imported.id) })

        try await services.notes.markAttachmentUpdated(id: imported.id, now: before.updatedAt.addingTimeInterval(60))

        let after = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: imported.id) })
        #expect(after.updatedAt > before.updatedAt)
        #expect(after.createdAt == before.createdAt)
    }

    @Test("Adopter copie ou déplace sans lire le fichier en mémoire")
    func adoptCopiesOrMoves() throws {
        let sources = try scratchDirectory()
        let store = AttachmentStore(directory: try scratchDirectory())
        let source = try write("contenu", named: "a.txt", in: sources)

        let copied = UUID()
        try store.adopt(fileAt: source, id: copied, fileExtension: "txt", move: false)
        #expect(FileManager.default.fileExists(atPath: source.path()))
        #expect(store.data(for: copied) == Data("contenu".utf8))

        let moved = UUID()
        try store.adopt(fileAt: source, id: moved, fileExtension: "txt", move: true)
        #expect(!FileManager.default.fileExists(atPath: source.path()))
        #expect(store.byteCount(for: moved) == 7)
    }

    @Test("Supprimer retire le fichier, quelle que soit son extension")
    func removeDeletesFile() throws {
        let directory = try scratchDirectory()
        let store = AttachmentStore(directory: directory)
        let id = UUID()
        try store.write(Data("x".utf8), id: id, fileExtension: "m4a")
        store.remove(id: id)
        #expect(!store.fileExists(id: id))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path()).isEmpty)
    }

    @Test("Une extension venue d'ailleurs est nettoyée, un nom étranger est refusé")
    func hostileNamesAreRejected() {
        #expect(AttachmentStore.sanitizedExtension("../../etc") == "etc")
        #expect(AttachmentStore.sanitizedExtension("") == "bin")
        #expect(AttachmentStore.sanitizedExtension("a.b/c") == "abc")
        #expect(AttachmentStore.sanitizedExtension("TRÈS-LONGUE-EXTENSION").count <= 10)

        let id = UUID()
        #expect(AttachmentStore.extensionOfStoredName("\(id.uuidString).pdf", id: id) == "pdf")
        #expect(AttachmentStore.extensionOfStoredName("\(UUID().uuidString).pdf", id: id) == nil)
        #expect(AttachmentStore.extensionOfStoredName("../\(id.uuidString).pdf", id: id) == nil)
        #expect(AttachmentStore.extensionOfStoredName("\(id.uuidString).", id: id) == nil)
        #expect(AttachmentStore.extensionOfStoredName("\(id.uuidString)../x", id: id) == nil)
    }
}

@Suite("Pièces jointes d'une note")
struct AttachmentImportTests {
    @Test("Chaque sorte de fichier donne le bon genre de bloc", arguments: [
        ("contrat.pdf", NoteBlock.Kind.file, "application/pdf"),
        ("balade.mp4", .video, "video/"),
        ("memo.m4a", .audio, "audio/"),
        ("liste.txt", .file, "text/plain"),
        ("archive.zip", .file, "application/zip"),
    ])
    func classification(name: String, kind: NoteBlock.Kind, mimeType: String) async throws {
        let services = try AppServices.inMemory()
        let source = try write("contenu", named: name, in: try scratchDirectory())
        let noteId = UUID()

        let imported = try #require(try await services.notes.addAttachment(fileAt: source, noteId: noteId))

        #expect(imported.kind == kind)
        #expect(imported.name == name)
        #expect(imported.block == NoteBlock(kind: kind, text: name, attachmentId: imported.id))
        #expect(services.attachments.data(for: imported.id) == Data("contenu".utf8))
        let record = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: imported.id) })
        #expect(record.noteId == noteId)
        #expect(record.mimeType.hasPrefix(mimeType))
        #expect(record.localFileName == "\(imported.id.uuidString).\((name as NSString).pathExtension)")
        // L'original n'est pas touché.
        #expect(FileManager.default.fileExists(atPath: source.path()))
    }

    @Test("Un nom donné remplace celui du fichier, et déplacer vide la source")
    func nameAndMove() async throws {
        let services = try AppServices.inMemory()
        let source = try write("x", named: "UUID-BIZARRE.mov", in: try scratchDirectory())

        let imported = try #require(
            try await services.notes.addAttachment(fileAt: source, name: "Vidéo du 6 novembre", noteId: UUID(), move: true)
        )

        #expect(imported.kind == .video)
        #expect(imported.name == "Vidéo du 6 novembre")
        #expect(!FileManager.default.fileExists(atPath: source.path()))
        #expect(services.attachments.fileExists(id: imported.id))
    }

    @Test("Une image est réduite en JPEG comme une photo, sans nom")
    func imageFileIsReencoded() async throws {
        let services = try AppServices.inMemory()
        let source = try scratchDirectory().appending(path: "dessin.png")
        try pngData().write(to: source)

        let imported = try #require(try await services.notes.addAttachment(fileAt: source, noteId: UUID()))

        #expect(imported.kind == .image)
        #expect(imported.name.isEmpty)
        #expect(services.attachments.fileName(for: imported.id).hasSuffix(".jpg"))
        let record = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: imported.id) })
        #expect(record.mimeType == "image/jpeg")
        #expect(record.width == 40)
    }

    @Test("Une image illisible est gardée comme un fichier, jamais perdue")
    func brokenImageBecomesFile() async throws {
        let services = try AppServices.inMemory()
        let source = try write("pas une image", named: "cassee.png", in: try scratchDirectory())

        let imported = try #require(try await services.notes.addAttachment(fileAt: source, noteId: UUID()))

        #expect(imported.kind == .file)
        #expect(services.attachments.fileName(for: imported.id).hasSuffix(".png"))
    }

    @Test("Dupliquer une note copie ses pièces jointes avec leur extension")
    func duplicateCopiesFiles() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Dossier")
        let source = try write("%PDF", named: "facture.pdf", in: try scratchDirectory())
        let imported = try #require(try await services.notes.addAttachment(fileAt: source, noteId: note.id))
        note.setBlocks([imported.block, NoteBlock(kind: .link, text: "Site", url: "https://exemple.fr")])
        try await services.notes.save(note)

        let copy = try #require(try await services.notes.duplicate(id: note.id))

        let copiedBlock = try #require(copy.blockList.first)
        let copiedId = try #require(copiedBlock.attachmentId)
        #expect(copiedId != imported.id)
        #expect(copiedBlock.text == "facture.pdf")
        #expect(services.attachments.fileName(for: copiedId) == "\(copiedId.uuidString).pdf")
        #expect(services.attachments.data(for: copiedId) == Data("%PDF".utf8))
        #expect(copy.blockList.last?.url == "https://exemple.fr")
        // L'original reste à lui.
        #expect(services.attachments.data(for: imported.id) == Data("%PDF".utf8))
    }

    @Test("Un fichier reçu d'une autre app devient une note qui le contient")
    func createNoteFromImportedFile() async throws {
        let services = try AppServices.inMemory()
        let source = try write("%PDF", named: "billet.pdf", in: try scratchDirectory())

        let note = try #require(try await services.notes.createNote(importing: source))

        let saved = try #require(try await services.notes.note(id: note.id))
        #expect(saved.blockList.first?.kind == .file)
        #expect(saved.blockList.first?.text == "billet.pdf")
        #expect(saved.plainText.contains("billet.pdf"))
        #expect(!saved.isBlank)
        #expect(FileManager.default.fileExists(atPath: source.path()))
    }

    @Test("Un fichier introuvable ne crée aucune note")
    func missingFileCreatesNothing() async throws {
        let services = try AppServices.inMemory()
        let missing = FileManager.default.temporaryDirectory.appending(path: "absent-\(UUID().uuidString).pdf")
        await #expect(throws: (any Error).self) { _ = try await services.notes.createNote(importing: missing) }
        let count = try await services.database.reader.read { try Note.fetchCount($0) }
        #expect(count == 0)
    }

    @Test("Purger la corbeille supprime les fichiers de toutes sortes")
    func purgeRemovesAnyFile() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "À purger")
        let source = try write("x", named: "son.m4a", in: try scratchDirectory())
        let imported = try #require(try await services.notes.addAttachment(fileAt: source, noteId: note.id))
        note.setBlocks([imported.block])
        try await services.notes.save(note)
        try await services.notes.trash(id: note.id, now: .now.addingTimeInterval(-40 * 86_400))

        try await services.trash.purgeExpired()

        #expect(!services.attachments.fileExists(id: imported.id))
    }

    @Test("Les listes ne prennent comme vignette que des images")
    func listThumbnailIgnoresOtherFiles() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Mélange")
        let pdf = try write("%PDF", named: "a.pdf", in: try scratchDirectory())
        let first = try #require(try await services.notes.addAttachment(fileAt: pdf, noteId: note.id))
        let image = try scratchDirectory().appending(path: "b.png")
        try pngData().write(to: image)
        let second = try #require(try await services.notes.addAttachment(fileAt: image, noteId: note.id))
        note.setBlocks([first.block, second.block])
        try await services.notes.save(note)

        let items = try await services.database.reader.read { try NoteListItem.fetchAll($0, sql: NoteListItem.query) }

        #expect(items.first?.firstImageId == second.id)
    }
}

@Suite("Blocs de pièces jointes")
struct AttachmentBlockTests {
    @Test("Lien, lieu, vidéo, son et fichier font l'aller-retour en JSON")
    func jsonRoundTrip() {
        let blocks = [
            NoteBlock(kind: .link, text: "Apple", url: "https://www.apple.com/fr/"),
            NoteBlock(kind: .place, text: "Tour Eiffel", latitude: 48.8584, longitude: 2.2945),
            NoteBlock(kind: .video, text: "Balade", attachmentId: UUID()),
            NoteBlock(kind: .audio, text: "Mémo", attachmentId: UUID()),
            NoteBlock(kind: .file, text: "Contrat.pdf", attachmentId: UUID()),
        ]
        #expect(NoteContent.decode(NoteContent.encode(blocks)) == blocks)
    }

    @Test("Aucun bloc de pièce jointe n'est vide, même sans texte")
    func attachmentsAreNeverBlank() {
        for kind in [NoteBlock.Kind.image, .video, .audio, .file, .link, .place, .table] {
            #expect(!NoteBlock(kind: kind).isBlank)
            #expect(kind.isAtomic)
        }
        #expect(NoteBlock(kind: .paragraph, text: "  ").isBlank)
        var note = Note()
        note.setBlocks([NoteBlock(kind: .file, text: "", attachmentId: UUID())])
        #expect(!note.isBlank)
        #expect(note.blocks != "[]")
    }

    @Test("Quels genres ont un fichier dans le magasin")
    func fileKinds() {
        #expect(Set([NoteBlock.Kind.image, .video, .audio, .file].filter(\.hasAttachmentFile)).count == 4)
        for kind in [NoteBlock.Kind.link, .place, .table, .paragraph] { #expect(!kind.hasAttachmentFile) }
    }

    @Test("Le texte brut contient les noms, titres, adresses et lieux, pour la recherche")
    func plainTextIsSearchable() {
        let blocks = [
            NoteBlock(kind: .file, text: "Contrat de location.pdf", attachmentId: UUID()),
            NoteBlock(kind: .link, text: "Apple", url: "https://www.apple.com/fr/"),
            NoteBlock(kind: .place, text: "Tour Eiffel, Paris", latitude: 48, longitude: 2),
            NoteBlock(kind: .image, attachmentId: UUID()),
        ]
        let text = NoteContent.plainText(of: blocks)
        #expect(text.contains("Contrat de location.pdf"))
        #expect(text.contains("Apple https://www.apple.com/fr/"))
        #expect(text.contains("Tour Eiffel, Paris"))
    }

    @Test("Une note retrouvée par le nom de son fichier")
    func searchFindsFileName() async throws {
        let services = try AppServices.inMemory()
        var note = Note()
        note.setBlocks([NoteBlock(kind: .file, text: "Contrat de location.pdf", attachmentId: UUID())])
        try await services.notes.save(note)

        let results = try await services.search.search("location")

        #expect(results.contains { if case .note(let found) = $0.item { found.id == note.id } else { false } })
    }

    @Test("Les adresses web sont lues avec indulgence mais sans danger", arguments: [
        ("apple.com", "https://apple.com"),
        ("  https://www.apple.com/fr/ ", "https://www.apple.com/fr/"),
        ("http://exemple.fr/a?b=1#c", "http://exemple.fr/a?b=1#c"),
        ("localhost", "https://localhost"),
    ])
    func validLinks(text: String, expected: String) {
        #expect(LinkAddress.url(from: text)?.absoluteString == expected)
    }

    @Test("Ce qui n'est pas une adresse web est refusé", arguments: [
        "", "   ", "bonjour tout le monde", "mailto:a@b.fr", "tel:0102030405", "javascript:alert(1)", "file:///etc/passwd", "sans-point",
        "https://", "ftp://exemple.fr",
    ])
    func invalidLinks(text: String) {
        #expect(LinkAddress.url(from: text) == nil)
    }

    @Test("Le nom du site est montré sans www")
    func displayHost() throws {
        #expect(LinkAddress.displayHost(of: try #require(URL(string: "https://www.apple.com/fr/"))) == "apple.com")
        #expect(LinkAddress.displayHost(of: try #require(URL(string: "https://docs.exemple.fr"))) == "docs.exemple.fr")
    }

    @Test("Un lieu s'ouvre dans Plans avec sa position et son nom")
    func mapsURL() throws {
        let block = NoteBlock(kind: .place, text: "Café & Thé, Paris", latitude: 48.8584, longitude: 2.2945)
        let url = try #require(block.mapsURL)
        #expect(url.absoluteString == "https://maps.apple.com/?ll=48.858400,2.294500&q=Caf%C3%A9%20%26%20Th%C3%A9,%20Paris")
        #expect(NoteBlock(kind: .place, text: "Sans position").mapsURL == nil)
        #expect(NoteBlock(kind: .link, url: "https://apple.com").linkURL?.host() == "apple.com")
        #expect(NoteBlock(kind: .link, url: "pas une adresse").linkURL == nil)
        #expect(NoteBlock(kind: .paragraph, url: "https://apple.com").linkURL == nil)
    }

    @Test("Une version plus ancienne lit un genre inconnu comme un paragraphe, avec son texte")
    func unknownKindIsAParagraph() throws {
        let json = #"[{"kind":"hologramme","text":"Du futur"}]"#
        let blocks = NoteContent.decode(json)
        #expect(blocks == [NoteBlock(kind: .paragraph, text: "Du futur")])
    }
}
