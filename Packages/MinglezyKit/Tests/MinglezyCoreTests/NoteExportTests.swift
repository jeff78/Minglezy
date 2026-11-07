import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import MinglezyCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

/// L'export d'une seule note en Markdown (décision D119).
@Suite("Export d'une note")
struct NoteExportTests {
    private func samplePNG() -> Data {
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
        if let image = context?.makeImage(), let destination = CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
        }
        return output as Data
    }

    private func note(_ title: String, _ blocks: [NoteBlock]) -> Note {
        var note = Note(title: title, now: fixed)
        note.setBlocks(blocks)
        return note
    }

    @Test("Une note sans pièce jointe sort en un seul fichier Markdown, nommé comme elle")
    func plainNote() async throws {
        let services = try AppServices.inMemory()
        let source = note("Courses", [NoteBlock(kind: .bullet, text: "Pain"), NoteBlock(kind: .bullet, text: "Lait")])

        #expect(!services.export.noteNeedsArchive(source))
        let url = try await services.export.makeNoteMarkdown(source, now: fixed)

        #expect(url.lastPathComponent == "Courses.md")
        let text = try String(contentsOf: url, encoding: .utf8)
        #expect(text.contains("# Courses"))
        #expect(text.contains("- Pain\n- Lait"))
    }

    @Test("Un titre avec des caractères interdits donne un nom de fichier valide, sans titre un nom par défaut")
    func fileNames() async throws {
        let services = try AppServices.inMemory()
        let slash = try await services.export.makeNoteMarkdown(note("a/b: c", [NoteBlock(text: "x")]), now: fixed)
        #expect(slash.lastPathComponent == "a-b- c.md")

        // Sans titre, la première ligne du texte en tient lieu.
        let untitled = try await services.export.makeNoteMarkdown(note("", [NoteBlock(text: "Idée du soir")]), now: fixed)
        #expect(untitled.lastPathComponent == "Idée du soir.md")
    }

    @Test("Une note avec une image sort en archive : le texte à la racine, l'image dans Images")
    func noteWithImage() async throws {
        let services = try AppServices.inMemory()
        var source = note("Plan", [NoteBlock(text: "Voir la photo")])
        try await services.notes.save(source)
        let imageId = try #require(try await services.notes.addImage(samplePNG(), noteId: source.id))
        source.setBlocks([NoteBlock(text: "Voir la photo"), NoteBlock(kind: .image, attachmentId: imageId)])

        #expect(services.export.noteNeedsArchive(source))
        let url = try await services.export.makeNoteMarkdown(source, now: fixed)

        #expect(url.lastPathComponent == "Plan.zip")
        let zip = try ZipReader(url: url)
        let imageName = "Images/\(services.attachments.fileName(for: imageId))"
        #expect(zip.names == ["Plan.md", imageName].sorted())
        #expect(zip.items.allSatisfy { $0.crcMatches })
        // Le fichier de la note est à la racine : le chemin de l'image n'a pas de « ../ ».
        #expect(zip.text("Plan.md")?.contains("![](\(imageName))") == true)
        #expect(zip.items.first { $0.name == imageName }?.data == services.attachments.data(for: imageId))
    }

    @Test("Un fichier joint est dans Fichiers, sous son nom")
    func noteWithFile() async throws {
        let services = try AppServices.inMemory()
        let source = note("Dossier", [NoteBlock(text: "Contrat ci-dessous")])
        try await services.notes.save(source)
        let temporary = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).txt")
        try Data("Bonjour".utf8).write(to: temporary)
        let imported = try #require(
            try await services.notes.addAttachment(fileAt: temporary, name: "Contrat.txt", noteId: source.id, move: true)
        )
        var withFile = source
        withFile.setBlocks([NoteBlock(text: "Contrat ci-dessous"), NoteBlock(kind: .file, text: "Contrat.txt", attachmentId: imported.id)])

        let url = try await services.export.makeNoteMarkdown(withFile, now: fixed)
        let zip = try ZipReader(url: url)
        #expect(zip.names == ["Dossier.md", "Fichiers/Contrat.txt"])
        #expect(zip.text("Fichiers/Contrat.txt") == "Bonjour")
        #expect(zip.text("Dossier.md")?.contains("](Fichiers/Contrat.txt)") == true)
    }

    @Test("Une image dont le fichier manque ne force pas l'archive")
    func missingImage() async throws {
        let services = try AppServices.inMemory()
        let source = note("Perdue", [NoteBlock(text: "Texte"), NoteBlock(kind: .image, attachmentId: UUID())])
        #expect(!services.export.noteNeedsArchive(source))
        let url = try await services.export.makeNoteMarkdown(source, now: fixed)
        #expect(url.pathExtension == "md")
    }

    @Test("Une case liée prend l'état de sa tâche, pas celui enregistré dans la note")
    func linkedCheckbox() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Payer", now: fixed)
        try await services.tasks.save(task)
        try await services.tasks.setDone(true, id: task.id)
        let source = note("Liste", [NoteBlock(kind: .checkbox, text: "Payer", isChecked: false, taskId: task.id)])

        let text = try String(contentsOf: try await services.export.makeNoteMarkdown(source, now: fixed), encoding: .utf8)
        #expect(text.contains("- [x] Payer"))
    }

    @Test("Deux exports de la même note ne s'écrasent pas")
    func separateFolders() async throws {
        let services = try AppServices.inMemory()
        let source = note("Idée", [NoteBlock(text: "x")])
        let first = try await services.export.makeNoteMarkdown(source, now: fixed)
        let second = try await services.export.makeNoteMarkdown(source, now: fixed)
        #expect(first != second)
        #expect(FileManager.default.fileExists(atPath: first.path))
        #expect(FileManager.default.fileExists(atPath: second.path))
    }
}
