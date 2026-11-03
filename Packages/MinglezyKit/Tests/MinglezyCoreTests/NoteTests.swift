import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import MinglezyCore

@Suite("Contenu des notes")
struct NoteContentTests {
    @Test("Les blocs survivent à l'enregistrement en JSON")
    func jsonRoundTrip() {
        let blocks = [
            NoteBlock(kind: .heading, text: "Plan"),
            NoteBlock(kind: .checkbox, text: "Appeler", isChecked: true),
            NoteBlock(kind: .image, attachmentId: UUID()),
            NoteBlock(kind: .paragraph),
        ]
        #expect(NoteContent.decode(NoteContent.encode(blocks)) == blocks)
    }

    @Test("Un genre inconnu devient un paragraphe")
    func unknownKind() {
        let blocks = NoteContent.decode(#"[{"kind":"table","text":"Données"}]"#)
        #expect(blocks == [NoteBlock(kind: .paragraph, text: "Données")])
    }

    @Test("Un JSON illisible donne une note vide")
    func invalidJSON() {
        #expect(NoteContent.decode("pas du json").isEmpty)
    }

    @Test("Les blocs vides de la fin sont retirés")
    func trailingBlanksAreTrimmed() {
        let blocks = [NoteBlock(text: "Salut"), NoteBlock(), NoteBlock(kind: .bullet, text: "  ")]
        #expect(NoteContent.normalized(blocks) == [NoteBlock(text: "Salut")])
    }

    @Test("Une image seule compte comme du contenu")
    func imageIsContent() {
        let blocks = NoteContent.normalized([NoteBlock(kind: .image, attachmentId: UUID()), NoteBlock()])
        #expect(blocks.count == 1)
    }

    @Test("Le texte brut ignore les images")
    func plainText() {
        let blocks = [NoteBlock(text: "Un"), NoteBlock(kind: .image, attachmentId: UUID()), NoteBlock(kind: .bullet, text: "Deux")]
        #expect(NoteContent.plainText(of: blocks) == "Un\nDeux")
    }

    @Test("Une note sans titre ni contenu est vide")
    func blankNote() {
        var note = Note()
        #expect(note.isBlank)
        note.setBlocks([NoteBlock(), NoteBlock()])
        #expect(note.isBlank)
        note.setBlocks([NoteBlock(text: "Idée")])
        #expect(!note.isBlank)
        #expect(note.plainText == "Idée")
    }
}

@Suite("Notes en base")
struct NoteRepositoryTests {
    @Test("Une note enregistrée est relue avec son contenu")
    func saveAndFetch() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Courses")
        note.setBlocks([NoteBlock(kind: .checkbox, text: "Pain")])
        try await services.notes.save(note)

        let fetched = try #require(try await services.notes.note(id: note.id))
        #expect(fetched.title == "Courses")
        #expect(fetched.blockList == [NoteBlock(kind: .checkbox, text: "Pain")])
    }

    @Test("Enregistrer deux fois met à jour la même note")
    func saveTwiceUpdates() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Brouillon")
        try await services.notes.save(note)
        note.title = "Version finale"
        try await services.notes.save(note)

        let count = try await services.database.reader.read { try Note.fetchCount($0) }
        #expect(count == 1)
        #expect(try await services.notes.note(id: note.id)?.title == "Version finale")
    }

    @Test("Les notes récentes excluent les notes vides et supprimées, de la plus récente à la plus ancienne")
    func recentNotes() async throws {
        let services = try AppServices.inMemory()
        var old = Note(title: "Ancienne", now: Date(timeIntervalSince1970: 1_000))
        old.setBlocks([NoteBlock(text: "a")])
        var recent = Note(title: "Récente", now: Date(timeIntervalSince1970: 2_000))
        recent.setBlocks([NoteBlock(text: "b")])
        let blank = Note(now: Date(timeIntervalSince1970: 3_000))
        var trashed = Note(title: "Supprimée", now: Date(timeIntervalSince1970: 4_000))
        trashed.setBlocks([NoteBlock(text: "c")])
        for note in [old, recent, blank, trashed] { try await services.notes.save(note) }
        try await services.notes.trash(id: trashed.id)

        var iterator = services.notes.observeRecent().makeAsyncIterator()
        let notes = try #require(try await iterator.next())
        #expect(notes.map(\.title) == ["Récente", "Ancienne"])
    }

    @Test("Une note qui n'a qu'une image apparaît dans les récentes")
    func imageOnlyNoteIsListed() async throws {
        let services = try AppServices.inMemory()
        var note = Note()
        note.setBlocks([NoteBlock(kind: .image, attachmentId: UUID())])
        try await services.notes.save(note)

        var iterator = services.notes.observeRecent().makeAsyncIterator()
        let notes = try #require(try await iterator.next())
        #expect(notes.map(\.id) == [note.id])
    }

    @Test("Supprimer garde la note en base avec une date de suppression")
    func trashIsSoft() async throws {
        let services = try AppServices.inMemory()
        let note = Note(title: "À jeter")
        try await services.notes.save(note)
        try await services.notes.trash(id: note.id)

        let fetched = try #require(try await services.notes.note(id: note.id))
        #expect(fetched.deletedAt != nil)
    }

    @Test("Une image ajoutée est réduite, enregistrée et rattachée à la note")
    func addImage() async throws {
        let services = try AppServices.inMemory()
        let source = try makePNG(width: 3_000, height: 2_000)
        let noteId = UUID()

        let id = try #require(try await services.notes.addImage(source, noteId: noteId))

        let stored = try #require(services.attachments.data(for: id))
        let size = try #require(pixelSize(of: stored))
        #expect(max(size.width, size.height) == 1_600)
        let record = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: id) })
        #expect(record.noteId == noteId)
        #expect(record.mimeType == "image/jpeg")
    }

    @Test("Des données qui ne sont pas une image sont refusées")
    func addInvalidImage() async throws {
        let services = try AppServices.inMemory()
        let id = try await services.notes.addImage(Data("pas une image".utf8), noteId: UUID())
        #expect(id == nil)
    }

    @Test("Une petite image n'est pas agrandie")
    func smallImageIsNotUpscaled() throws {
        let encoded = try #require(ImageEncoder.jpeg(from: try makePNG(width: 200, height: 100)))
        #expect(encoded.width == 200)
        #expect(encoded.height == 100)
    }

    private func makePNG(width: Int, height: Int) throws -> Data {
        let context = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        )
        context.setFillColor(CGColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let image = try #require(context.makeImage())
        let output = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return output as Data
    }

    private func pixelSize(of data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = properties[kCGImagePropertyPixelWidth] as? Int,
            let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return (width, height)
    }
}
