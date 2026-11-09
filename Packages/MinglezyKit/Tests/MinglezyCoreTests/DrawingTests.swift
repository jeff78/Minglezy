import Foundation
import GRDB
import PencilKit
import Testing
import UIKit

@testable import MinglezyCore

/// Un trait de stylo de (20, 30) à (220, 130), assez long pour qu'on le voie sur une image.
private func sampleDrawing(extraStroke: Bool = false) -> PKDrawing {
    func stroke(from start: CGPoint, to end: CGPoint) -> PKStroke {
        let points = [start, end].enumerated().map { index, location in
            PKStrokePoint(
                location: location,
                timeOffset: Double(index) * 0.1,
                size: CGSize(width: 6, height: 6),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: points, creationDate: .now))
    }
    var strokes = [stroke(from: CGPoint(x: 20, y: 30), to: CGPoint(x: 220, y: 130))]
    if extraStroke { strokes.append(stroke(from: CGPoint(x: 20, y: 130), to: CGPoint(x: 220, y: 30))) }
    return PKDrawing(strokes: strokes)
}

@Suite("Dessins")
struct DrawingTests {
    @Test("Un dessin est une pièce jointe : atomique, avec un fichier, et relu à l'identique en JSON")
    func blockKind() throws {
        #expect(NoteBlock.Kind.drawing.isAtomic)
        #expect(NoteBlock.Kind.drawing.hasAttachmentFile)
        let block = NoteBlock(kind: .drawing, attachmentId: UUID())
        let decoded = try JSONDecoder().decode(NoteBlock.self, from: JSONEncoder().encode(block))
        #expect(decoded == block)
        // Un dessin n'est jamais un bloc vide, même sans texte.
        #expect(!block.isBlank)
    }

    @Test("La taille du papier fait l'aller-retour en JSON, et un dessin plus ancien n'en a pas")
    func sizeRoundTrip() throws {
        let block = NoteBlock(kind: .drawing, attachmentId: UUID(), width: 412, height: 230)
        let decoded = try JSONDecoder().decode(NoteBlock.self, from: JSONEncoder().encode(block))
        #expect(decoded == block)
        #expect(decoded.width == 412 && decoded.height == 230)

        let older = try JSONDecoder().decode(NoteBlock.self, from: Data(#"{"kind":"drawing","attachmentId":"\#(UUID().uuidString)"}"#.utf8))
        #expect(older.width == nil && older.height == nil)
        // Sans taille, rien n'est écrit.
        let json = try #require(String(data: JSONEncoder().encode(NoteBlock(kind: .drawing, attachmentId: UUID())), encoding: .utf8))
        #expect(!json.contains("\"w\"") && !json.contains("\"h\""))
    }

    @Test("La taille du papier est celle du tracé plus sa marge, et un dessin vide n'en a pas")
    func paperSize() throws {
        let size = try #require(DrawingRenderer.size(of: sampleDrawing().dataRepresentation()))
        let bounds = sampleDrawing().bounds
        #expect(size.width == Int((bounds.width + DrawingRenderer.margin * 2).rounded(.up)))
        #expect(size.height == Int((bounds.height + DrawingRenderer.margin * 2).rounded(.up)))
        // Elle suit l'image qu'on en fait.
        let image = try #require(DrawingRenderer.image(of: sampleDrawing(), scale: 1))
        #expect(abs(CGFloat(size.width) - image.size.width) < 1.5)
        #expect(abs(CGFloat(size.height) - image.size.height) < 1.5)
        #expect(DrawingRenderer.size(of: PKDrawing().dataRepresentation()) == nil)
        #expect(DrawingRenderer.size(of: Data("pas un dessin".utf8)) == nil)
    }

    @Test("Une version plus ancienne lit un dessin comme un paragraphe")
    func olderVersionReadsAParagraph() throws {
        let json = #"{"kind":"drawing","attachmentId":"\#(UUID().uuidString)"}"#
        let current = try JSONDecoder().decode(NoteBlock.self, from: Data(json.utf8))
        #expect(current.kind == .drawing)
        let future = try JSONDecoder().decode(NoteBlock.self, from: Data(#"{"kind":"hologram"}"#.utf8))
        #expect(future.kind == .paragraph)
    }

    @Test("Le rendu donne une image sur papier blanc, rognée autour du tracé")
    func rendering() throws {
        let image = try #require(DrawingRenderer.image(of: sampleDrawing(), scale: 1))
        // Le tracé fait 200 sur 100 environ, plus la marge et l'épaisseur du trait.
        #expect(image.size.width > 200 + DrawingRenderer.margin)
        #expect(image.size.width < 200 + DrawingRenderer.margin * 2 + 20)
        #expect(image.size.height > 100 + DrawingRenderer.margin)
        let png = try #require(DrawingRenderer.pngData(from: sampleDrawing().dataRepresentation()))
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }

    @Test("Dans la note, le dessin suit le mode sombre, mais l'export reste sur papier blanc (D139)")
    func darkPaper() throws {
        func corner(_ image: UIImage) throws -> CGFloat {
            let cgImage = try #require(image.cgImage)
            var pixel = [UInt8](repeating: 0, count: 4)
            let context = try #require(
                CGContext(
                    data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ))
            // Le coin en haut à gauche est dans la marge : c'est le papier.
            let size = CGSize(width: cgImage.width, height: cgImage.height)
            context.draw(cgImage, in: CGRect(origin: CGPoint(x: 0, y: 1 - size.height), size: size))
            return CGFloat(pixel[0]) / 255
        }
        let light = try #require(DrawingRenderer.image(of: sampleDrawing(), scale: 1, style: .light))
        let dark = try #require(DrawingRenderer.image(of: sampleDrawing(), scale: 1, style: .dark))
        #expect(try corner(light) > 0.95, "Papier blanc en mode clair")
        #expect(try corner(dark) < 0.1, "Fond noir en mode sombre")
        // L'export garde le papier blanc, quel que soit le mode.
        let exported = try #require(DrawingRenderer.image(from: sampleDrawing().dataRepresentation()))
        #expect(try corner(exported) > 0.95)
        // La carte reçoit une image qui a ses deux versions.
        let adaptive = try #require(DrawingRenderer.adaptiveImage(from: sampleDrawing().dataRepresentation(), scale: 1))
        let darkVariant = adaptive.imageAsset?.image(with: UITraitCollection(userInterfaceStyle: .dark))
        #expect(try corner(#require(darkVariant)) < 0.1)
    }

    @Test("Un dessin vide ou illisible n'a pas d'image")
    func emptyDrawing() {
        #expect(DrawingRenderer.image(of: PKDrawing()) == nil)
        #expect(DrawingRenderer.isEmpty(PKDrawing().dataRepresentation()))
        #expect(DrawingRenderer.isEmpty(Data("pas un dessin".utf8)))
        #expect(!DrawingRenderer.isEmpty(sampleDrawing().dataRepresentation()))
        #expect(DrawingRenderer.pngData(from: Data("pas un dessin".utf8)) == nil)
    }

    @Test("Le rendu limite la taille de l'image")
    func renderingIsBounded() throws {
        let image = try #require(DrawingRenderer.image(of: sampleDrawing(), scale: 10, maxPixelSize: 100))
        let pixels = max(image.size.width, image.size.height) * image.scale
        #expect(pixels <= 101)
    }

    @Test("Ajouter un dessin le range sous l'extension .drawing, avec sa fiche")
    func addDrawing() async throws {
        let services = try AppServices.inMemory()
        let note = Note()
        let data = sampleDrawing().dataRepresentation()

        let id = try await services.notes.addDrawing(data, noteId: note.id)

        #expect(services.attachments.fileName(for: id) == "\(id.uuidString).drawing")
        #expect(services.attachments.data(for: id) == data)
        let record = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: id) })
        #expect(record.noteId == note.id)
        #expect(record.mimeType == DrawingRenderer.mimeType)
        #expect(record.localFileName == "\(id.uuidString).drawing")
    }

    @Test("Reprendre un dessin garde son identifiant, change son fichier et sa date")
    func updateDrawing() async throws {
        let services = try AppServices.inMemory()
        let id = try await services.notes.addDrawing(sampleDrawing().dataRepresentation(), noteId: UUID())
        let before = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: id) })

        let newer = sampleDrawing(extraStroke: true).dataRepresentation()
        try await services.notes.updateDrawing(newer, id: id, now: before.updatedAt.addingTimeInterval(60))

        #expect(services.attachments.data(for: id) == newer)
        #expect(services.attachments.fileName(for: id) == "\(id.uuidString).drawing")
        let after = try #require(try await services.database.reader.read { try Attachment.fetchOne($0, key: id) })
        #expect(after.updatedAt > before.updatedAt)
        #expect(after.createdAt == before.createdAt)
        #expect(DrawingRenderer.drawing(from: newer)?.strokes.count == 2)
    }

    @Test("Dupliquer une note copie ses dessins, qui vivent ensuite chacun leur vie")
    func duplicateCopiesDrawings() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Croquis")
        let data = sampleDrawing().dataRepresentation()
        let id = try await services.notes.addDrawing(data, noteId: note.id)
        note.setBlocks([NoteBlock(kind: .drawing, attachmentId: id)])
        try await services.notes.save(note)

        let copy = try #require(try await services.notes.duplicate(id: note.id))
        let copiedId = try #require(copy.blockList.first?.attachmentId)
        #expect(copiedId != id)
        #expect(services.attachments.fileName(for: copiedId) == "\(copiedId.uuidString).drawing")

        try await services.notes.updateDrawing(sampleDrawing(extraStroke: true).dataRepresentation(), id: copiedId)
        #expect(services.attachments.data(for: id) == data)
    }

    @Test("La note qui ne contient qu'un dessin n'est pas vide et reste dans les listes")
    func noteWithOnlyADrawing() async throws {
        let services = try AppServices.inMemory()
        var note = Note()
        let id = try await services.notes.addDrawing(sampleDrawing().dataRepresentation(), noteId: note.id)
        note.setBlocks([NoteBlock(kind: .drawing, attachmentId: id)])
        try await services.notes.save(note)

        let saved = try #require(try await services.notes.note(id: note.id))
        #expect(!saved.isBlank)
        #expect(saved.blocks != "[]")
        #expect(saved.blockList.first?.kind == .drawing)
    }

    @Test("Purger la corbeille supprime le fichier du dessin")
    func purgeRemovesDrawing() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "À purger")
        let id = try await services.notes.addDrawing(sampleDrawing().dataRepresentation(), noteId: note.id)
        note.setBlocks([NoteBlock(kind: .drawing, attachmentId: id)])
        try await services.notes.save(note)
        try await services.notes.trash(id: note.id, now: .now.addingTimeInterval(-40 * 86_400))

        try await services.trash.purgeExpired()

        #expect(!services.attachments.fileExists(id: id))
    }

    @Test("L'export écrit le dessin en PNG, dans Images, et le lie depuis la note")
    func export() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Croquis")
        let id = try await services.notes.addDrawing(sampleDrawing().dataRepresentation(), noteId: note.id)
        let emptyId = try await services.notes.addDrawing(PKDrawing().dataRepresentation(), noteId: note.id)
        note.setBlocks([
            NoteBlock(text: "Voici"), NoteBlock(kind: .drawing, attachmentId: id), NoteBlock(kind: .drawing, attachmentId: emptyId),
        ])
        try await services.notes.save(note)

        let (url, summary) = try await services.export.makeArchive()

        #expect(summary.images == 1)
        let zip = try ZipReader(url: url)
        let path = "Images/\(id.uuidString).png"
        #expect(zip.names.contains(path))
        #expect(zip.names.allSatisfy { !$0.hasSuffix(".drawing") })
        let png = try #require(zip.items.first { $0.name == path }?.data)
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        let markdown = try #require(zip.text("Notes/Croquis.md"))
        #expect(markdown.contains("![](../Images/\(id.uuidString).png)"))
        // Un dessin vide ne laisse pas de lien vers un fichier absent.
        #expect(!markdown.contains(emptyId.uuidString))
    }
}
