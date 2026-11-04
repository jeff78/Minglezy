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

@Suite("Enregistrement depuis l'éditeur")
struct EditedNoteTests {
    private func note(_ title: String, _ text: String) -> Note {
        var note = Note(title: title)
        note.setBlocks([NoteBlock(text: text)])
        return note
    }

    @Test("Un enregistrement normal met la note à jour et renvoie la note de la base")
    func normalSave() async throws {
        let services = try AppServices.inMemory()
        let original = note("Courses", "Pain")
        try await services.notes.save(original)
        let stored = try #require(try await services.notes.note(id: original.id))

        var edited = stored
        edited.setBlocks([NoteBlock(text: "Pain et lait")])
        edited.updatedAt = .now
        let saved = try await services.notes.saveEdited(edited, basedOn: stored)

        #expect(saved.id == original.id)
        #expect(saved.plainText == "Pain et lait")
        #expect(try await services.notes.note(id: original.id)?.plainText == "Pain et lait")
    }

    @Test("Plusieurs enregistrements de suite ne créent jamais de copie")
    func repeatedSavesNeverConflict() async throws {
        let services = try AppServices.inMemory()
        var current = note("Courses", "Pain")
        try await services.notes.save(current)
        current = try #require(try await services.notes.note(id: current.id))

        for index in 1...25 {
            let known = current
            current.setBlocks([NoteBlock(text: "Pain \(index)")])
            current.updatedAt = .now
            current = try await services.notes.saveEdited(current, basedOn: known)
        }
        let count = try await services.database.reader.read { try Note.fetchCount($0) }
        #expect(count == 1)
    }

    @Test("Une note modifiée ailleurs pendant l'édition n'est pas écrasée, la frappe part dans une copie")
    func externalChangeKeepsBothVersions() async throws {
        let services = try AppServices.inMemory()
        let original = note("Courses", "Pain")
        try await services.notes.save(original)
        let opened = try #require(try await services.notes.note(id: original.id))

        // La synchronisation écrit une version plus récente pendant que l'éditeur est ouvert.
        var remote = opened
        remote.setBlocks([NoteBlock(text: "Pain venu d'ailleurs")])
        remote.updatedAt = opened.updatedAt.addingTimeInterval(60)
        try await services.notes.save(remote)

        var typed = opened
        typed.setBlocks([NoteBlock(text: "Pain tapé ici")])
        typed.updatedAt = .now
        let saved = try await services.notes.saveEdited(typed, basedOn: opened)

        #expect(saved.id != original.id)
        #expect(saved.title == "Courses (copie en conflit)")
        #expect(saved.plainText == "Pain tapé ici")
        #expect(try await services.notes.note(id: original.id)?.plainText == "Pain venu d'ailleurs")
    }

    @Test("Un changement venu d'ailleurs qui ne touche pas au contenu n'est pas un conflit")
    func externalFavoriteIsNotAConflict() async throws {
        let services = try AppServices.inMemory()
        let original = note("Courses", "Pain")
        try await services.notes.save(original)
        let opened = try #require(try await services.notes.note(id: original.id))

        try await services.notes.setFavorite(true, id: original.id, now: opened.updatedAt.addingTimeInterval(60))

        var typed = opened
        typed.setBlocks([NoteBlock(text: "Pain et lait")])
        let saved = try await services.notes.saveEdited(typed, basedOn: opened)

        #expect(saved.id == original.id)
        let count = try await services.database.reader.read { try Note.fetchCount($0) }
        #expect(count == 1)
        // Le favori posé ailleurs n'est pas défait par l'enregistrement de l'éditeur, qui ne l'a pas touché.
        #expect(saved.isFavorite)
        #expect(saved.plainText == "Pain et lait")
    }

    @Test("Un rangement fait ailleurs pendant l'édition est gardé, sauf si l'éditeur a rangé la note lui aussi")
    func externalMoveIsKept() async throws {
        let services = try AppServices.inMemory()
        let home = Space(kind: .folder, name: "Maison")
        let work = Space(kind: .folder, name: "Travail")
        try await services.spaces.save(home)
        try await services.spaces.save(work)
        let original = note("Courses", "Pain")
        try await services.notes.save(original)
        let opened = try #require(try await services.notes.note(id: original.id))

        try await services.notes.move(id: original.id, to: home.id, now: opened.updatedAt.addingTimeInterval(60))
        var typed = opened
        typed.setBlocks([NoteBlock(text: "Pain et lait")])
        let kept = try await services.notes.saveEdited(typed, basedOn: opened)
        #expect(kept.spaceId == home.id)

        try await services.notes.move(id: original.id, to: home.id, now: kept.updatedAt.addingTimeInterval(60))
        var movedHere = kept
        movedHere.spaceId = work.id
        let chosen = try await services.notes.saveEdited(movedHere, basedOn: kept)
        #expect(chosen.spaceId == work.id)
    }

    @Test("La copie en conflit duplique les images de la version de l'éditeur")
    func conflictCopyOwnsItsImages() async throws {
        let services = try AppServices.inMemory()
        let original = note("Photo", "Légende")
        try await services.notes.save(original)
        let imageId = try #require(try await services.notes.addImage(sampleJPEGData(), noteId: original.id))
        var opened = try #require(try await services.notes.note(id: original.id))
        opened.setBlocks([NoteBlock(text: "Légende"), NoteBlock(kind: .image, attachmentId: imageId)])
        opened.updatedAt = .now
        try await services.notes.save(opened)
        opened = try #require(try await services.notes.note(id: original.id))

        var remote = opened
        remote.setBlocks([NoteBlock(text: "Autre légende")])
        remote.updatedAt = opened.updatedAt.addingTimeInterval(60)
        try await services.notes.save(remote)

        var typed = opened
        typed.setBlocks(opened.blockList + [NoteBlock(text: "Suite")])
        let saved = try await services.notes.saveEdited(typed, basedOn: opened)

        let copiedImage = try #require(saved.blockList.first { $0.kind == .image }?.attachmentId)
        #expect(copiedImage != imageId)
        #expect(services.attachments.data(for: copiedImage) == services.attachments.data(for: imageId))
    }
}

private func sampleJPEGData() -> Data {
    let context = CGContext(
        data: nil,
        width: 8,
        height: 8,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
    context?.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1)
    context?.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
    let output = NSMutableData()
    if let image = context?.makeImage(),
        let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil)
    {
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
    return output as Data
}
