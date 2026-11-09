import Foundation
import GRDB
import Testing
import UIKit

@testable import MinglezyCore

/// Une image (JPEG) avec du texte imprimé en gros, sur fond blanc.
private func imageData(lines: [String]) -> Data {
    let size = CGSize(width: 1600, height: 220 * CGFloat(lines.count) + 100)
    let image = UIGraphicsImageRenderer(size: size).image { context in
        UIColor.white.setFill()
        context.fill(CGRect(origin: .zero, size: size))
        for (index, line) in lines.enumerated() {
            (line as NSString).draw(
                at: CGPoint(x: 60, y: 60 + 220 * CGFloat(index)),
                withAttributes: [.font: UIFont.systemFont(ofSize: 130), .foregroundColor: UIColor.black]
            )
        }
    }
    return image.jpegData(compressionQuality: 0.9) ?? Data()
}

/// Un PDF dont la page porte un vrai texte.
private func textPDF(_ text: String) -> Data {
    UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
        context.beginPage()
        (text as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 24)])
    }
}

/// Un PDF qui n'est que l'image d'une page : un scan, sans texte à lire par le document lui-même.
private func scannedPDF(lines: [String]) -> Data {
    let page = UIImage(data: imageData(lines: lines)) ?? UIImage()
    return UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 300)).pdfData { context in
        context.beginPage()
        page.draw(in: CGRect(x: 0, y: 0, width: 612, height: 300))
    }
}

private func write(_ data: Data, named name: String) throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString)-\(name)")
    try data.write(to: url)
    return url
}

/// Ajoute une image à une note enregistrée, comme le fait l'éditeur, et renvoie la note.
@discardableResult
private func addImage(_ data: Data, to services: AppServices, title: String = "Note") async throws -> (note: Note, attachmentId: UUID) {
    var note = Note(title: title)
    let id = try #require(try await services.notes.addImage(data, noteId: note.id))
    note.setBlocks([NoteBlock(kind: .image, attachmentId: id)])
    try await services.notes.save(note)
    return (note, id)
}

@Suite("Lecture du texte")
struct TextRecognizerTests {
    @Test("Le texte imprimé d'une image est lu, accents compris")
    func readsPrintedText() async throws {
        let url = try write(imageData(lines: ["Facture électricité", "Numéro 4821"]), named: "facture.jpg")
        let text = try #require(await TextRecognizer.text(inImageAt: url)).lowercased()
        #expect(text.contains("facture"))
        #expect(text.contains("4821"))
    }

    @Test("Une image sans texte donne un texte vide, un fichier illisible donne nil")
    func blankAndBroken() async throws {
        let blank = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 600)).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        }
        #expect(try await TextRecognizer.text(inImageAt: write(blank, named: "vide.jpg")) == "")
        #expect(try await TextRecognizer.text(inImageAt: write(Data("pas une image".utf8), named: "faux.jpg")) == nil)
    }

    @Test("Un PDF avec du texte est lu directement")
    func readsPDFTextLayer() async throws {
        let url = try write(textPDF("Contrat de location signé le douze mars"), named: "contrat.pdf")
        let text = try #require(await TextRecognizer.text(inPDFAt: url)).lowercased()
        #expect(text.contains("contrat de location"))
    }

    @Test("Un PDF scanné, sans texte, est lu par la vision")
    func readsScannedPDF() async throws {
        let url = try write(scannedPDF(lines: ["Ordonnance médicale"]), named: "scan.pdf")
        let text = try #require(await TextRecognizer.text(inPDFAt: url)).lowercased()
        #expect(text.contains("ordonnance"))
    }
}

@Suite("Texte des pièces jointes dans la recherche")
struct AttachmentTextSearchTests {
    @Test("Le texte d'une image est lu une fois, puis la note est trouvée par ce texte")
    func findsNoteByImageText() async throws {
        let services = try AppServices.inMemory()
        let (note, _) = try await addImage(imageData(lines: ["Facture électricité"]), to: services, title: "Maison")
        #expect(try await services.search.search("facture").isEmpty, "Rien n'est lu tant que la lecture n'a pas tourné")

        #expect(await services.attachmentText.indexPending() == 1)
        #expect(await services.attachmentText.indexPending() == 0, "Un fichier lu n'est pas relu")

        let results = try await services.search.search("electricite")
        #expect(results.count == 1)
        let result = try #require(results.first)
        #expect(result.id == note.id)
        #expect(result.foundIn == .image)
        #expect(result.title == "Maison")
        #expect(result.snippet.contains(SearchMarkup.start))
    }

    @Test("Le texte d'un PDF, avec texte ou scanné, fait trouver la note, et le résultat dit « document »")
    func findsNoteByPDFText() async throws {
        let services = try AppServices.inMemory()
        for (name, data) in [("a.pdf", textPDF("Bail commercial renouvelé")), ("b.pdf", scannedPDF(lines: ["Ordonnance médicale"]))] {
            var note = Note(title: name)
            let imported = try #require(try await services.notes.addAttachment(fileAt: write(data, named: name), noteId: note.id))
            note.setBlocks([imported.block])
            try await services.notes.save(note)
        }
        #expect(await services.attachmentText.indexPending() == 2)

        let bail = try await services.search.search("bail")
        #expect(bail.map(\.foundIn) == [.document])
        let scan = try await services.search.search("ordonnance")
        #expect(scan.map(\.foundIn) == [.document])
    }

    @Test("Une note trouvée par son texte et par celui d'une image n'apparaît qu'une fois, avec son propre texte")
    func noteAppearsOnce() async throws {
        let services = try AppServices.inMemory()
        let (note, id) = try await addImage(imageData(lines: ["Facture électricité"]), to: services, title: "Facture du mois")
        var edited = note
        edited.setBlocks([NoteBlock(kind: .paragraph, text: "Une facture à payer"), NoteBlock(kind: .image, attachmentId: id)])
        try await services.notes.save(edited)
        await services.attachmentText.indexPending()

        let results = try await services.search.search("facture")
        #expect(results.count == 1)
        #expect(results.first?.foundIn == nil)
    }

    @Test("Une note à la corbeille, ou une image retirée de la note, ne se trouve plus par son texte")
    func hidesTrashedAndRemovedImages() async throws {
        let services = try AppServices.inMemory()
        let (kept, _) = try await addImage(imageData(lines: ["Facture électricité"]), to: services, title: "Gardée")
        let (removed, _) = try await addImage(imageData(lines: ["Facture électricité"]), to: services, title: "Retirée")
        await services.attachmentText.indexPending()
        #expect(try await services.search.search("facture").count == 2)

        var withoutImage = removed
        withoutImage.setBlocks([NoteBlock(kind: .paragraph, text: "Plus d'image ici")])
        try await services.notes.save(withoutImage)
        #expect(try await services.search.search("facture").map(\.id) == [kept.id])

        try await services.notes.trash(id: kept.id)
        #expect(try await services.search.search("facture").isEmpty)
        try await services.trash.restoreNote(id: kept.id)
        #expect(try await services.search.search("facture").map(\.id) == [kept.id], "Restaurée, la note revient")
    }

    @Test("La purge de la corbeille efface le texte lu, et l'index avec")
    func purgeRemovesText() async throws {
        let services = try AppServices.inMemory()
        let (note, _) = try await addImage(imageData(lines: ["Facture électricité"]), to: services)
        await services.attachmentText.indexPending()
        try await services.notes.trash(id: note.id)
        _ = try await services.trash.deleteNotesPermanently(ids: [note.id])

        let counts = try await services.database.reader.read { db in
            (try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM attachmentText") ?? -1,
             try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM searchEntry WHERE kind = 'attachment'") ?? -1)
        }
        #expect(counts.0 == 0 && counts.1 == 0)
    }

    @Test("Un PDF annoté, dont la date change, est relu")
    func rereadsChangedFile() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Dossier")
        let first = try write(textPDF("Premier texte"), named: "a.pdf")
        let imported = try #require(try await services.notes.addAttachment(fileAt: first, noteId: note.id))
        note.setBlocks([imported.block])
        try await services.notes.save(note)
        await services.attachmentText.indexPending()
        #expect(try await services.search.search("premier").count == 1)

        try services.attachments.replaceContents(of: imported.id, withFileAt: write(textPDF("Second texte"), named: "b.pdf"))
        try await services.notes.markAttachmentUpdated(id: imported.id, now: .now.addingTimeInterval(60))
        #expect(await services.attachmentText.indexPending() == 1)
        #expect(try await services.search.search("premier").isEmpty)
        #expect(try await services.search.search("second").count == 1)
    }

    @Test("Un dessin n'est jamais lu, un fichier absent est laissé pour plus tard, une image sans texte est notée lue")
    func skipsDrawingsAndMissingFiles() async throws {
        let services = try AppServices.inMemory()
        let noteId = UUID()
        _ = try await services.notes.addDrawing(Data([1, 2, 3]), noteId: noteId)
        let ghost = Attachment(noteId: noteId, localFileName: "x.jpg", mimeType: "image/jpeg")
        try await services.database.writer.write { try ghost.insert($0) }
        #expect(await services.attachmentText.indexPending() == 0)

        let blank = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 300)).jpegData(withCompressionQuality: 0.9) { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 300))
        }
        _ = try await services.notes.addImage(blank, noteId: noteId)
        #expect(await services.attachmentText.indexPending() == 1)
        #expect(await services.attachmentText.indexPending() == 0)
    }

    @Test("Les étiquettes se combinent avec le texte d'une image")
    func tagsWithImageText() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Maison #papiers")
        let id = try #require(try await services.notes.addImage(imageData(lines: ["Facture électricité"]), noteId: note.id))
        note.setBlocks([NoteBlock(kind: .image, attachmentId: id)])
        try await services.notes.save(note)
        await services.attachmentText.indexPending()

        #expect(try await services.search.search("#papiers facture").count == 1)
        #expect(try await services.search.search("#autre facture").isEmpty)
    }

    // MARK: - Réservé à Plus (décision D127)

    @Test("Sans Plus, le texte d'une image ou d'un PDF ne fait pas trouver la note, avec Plus il la fait trouver")
    func mediaTextNeedsPlus() async throws {
        let services = try AppServices.inMemory()
        let (image, _) = try await addImage(imageData(lines: ["Facture électricité"]), to: services, title: "Maison")
        var scan = Note(title: "Papiers")
        let imported = try #require(try await services.notes.addAttachment(fileAt: write(textPDF("Bail commercial"), named: "a.pdf"), noteId: scan.id))
        scan.setBlocks([imported.block])
        try await services.notes.save(scan)
        #expect(await services.attachmentText.indexPending() == 2)

        #expect(try await services.search.search("electricite", includingMediaText: false).isEmpty)
        #expect(try await services.search.search("bail", includingMediaText: false).isEmpty)
        #expect(try await services.search.search("electricite", includingMediaText: true).map(\.id) == [image.id])
        #expect(try await services.search.search("bail").map(\.id) == [scan.id], "Par défaut, tout est cherché")
    }

    @Test("Sans Plus, une note se trouve toujours par son propre texte, même si elle a une image qui dit la même chose")
    func ownTextStillFoundWithoutPlus() async throws {
        let services = try AppServices.inMemory()
        let (note, id) = try await addImage(imageData(lines: ["Facture électricité"]), to: services, title: "Facture du mois")
        var edited = note
        edited.setBlocks([NoteBlock(kind: .paragraph, text: "Une facture à payer"), NoteBlock(kind: .image, attachmentId: id)])
        try await services.notes.save(edited)
        await services.attachmentText.indexPending()

        let results = try await services.search.search("facture", includingMediaText: false)
        #expect(results.map(\.id) == [note.id])
        #expect(results.first?.foundIn == nil)
    }

    @Test("Sans Plus, les étiquettes se cherchent toujours, mais sans le texte de l'image")
    func tagsWithoutPlus() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Maison #papiers")
        let id = try #require(try await services.notes.addImage(imageData(lines: ["Facture électricité"]), noteId: note.id))
        note.setBlocks([NoteBlock(kind: .image, attachmentId: id)])
        try await services.notes.save(note)
        await services.attachmentText.indexPending()

        #expect(try await services.search.search("#papiers", includingMediaText: false).map(\.id) == [note.id])
        #expect(try await services.search.search("#papiers facture", includingMediaText: false).isEmpty)
        #expect(try await services.search.search("#papiers facture", includingMediaText: true).count == 1)
    }

    @Test("Le texte lu continue d'être gardé sans Plus : il sert dès l'abonnement")
    func textIsStillReadWithoutPlus() async throws {
        let services = try AppServices.inMemory()
        try await addImage(imageData(lines: ["Facture électricité"]), to: services)
        #expect(await services.attachmentText.indexPending() == 1)
        #expect(try await services.search.search("electricite", includingMediaText: false).isEmpty)
        // L'abonnement arrive : la même note est trouvée aussitôt, sans nouvelle lecture.
        #expect(await services.attachmentText.indexPending() == 0)
        #expect(try await services.search.search("electricite", includingMediaText: true).count == 1)
    }
}
