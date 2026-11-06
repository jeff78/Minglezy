import Foundation
import Testing

@testable import MinglezyCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

private func file(_ content: Data, named name: String) throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: name)
    try content.write(to: url)
    return url
}

@Suite("Export des pièces jointes")
struct AttachmentExportTests {
    @Test("Les fichiers joints sont dans l'archive, reliés depuis la note")
    func filesAreExportedAndLinked() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Dossier de location")
        let pdf = try await services.notes.addAttachment(fileAt: try file(Data("%PDF-1.4 contrat".utf8), named: "Contrat de location.pdf"), noteId: note.id)
        let sound = try await services.notes.addAttachment(fileAt: try file(Data("son".utf8), named: "x.m4a"), name: "Mémo vocal", noteId: note.id)
        let movie = try await services.notes.addAttachment(fileAt: try file(Data("film".utf8), named: "y.mp4"), name: "Visite", noteId: note.id)
        note.setBlocks([
            NoteBlock(text: "Pièces du dossier"),
            try #require(pdf).block, try #require(sound).block, try #require(movie).block,
            NoteBlock(kind: .link, text: "Annonce [lien]", url: "https://exemple.fr/annonce(1)"),
            NoteBlock(kind: .place, text: "Café & Thé", latitude: 48.85, longitude: 2.35),
        ])
        try await services.notes.save(note)

        let (url, summary) = try await services.export.makeArchive(now: fixed)

        #expect(summary.files == 3)
        #expect(summary.images == 0)
        let zip = try ZipReader(url: url)
        #expect(zip.names.contains("Fichiers/Contrat de location.pdf"))
        #expect(zip.names.contains("Fichiers/Mémo vocal.m4a"))
        #expect(zip.names.contains("Fichiers/Visite.mp4"))
        #expect(zip.items.first { $0.name == "Fichiers/Contrat de location.pdf" }?.data == Data("%PDF-1.4 contrat".utf8))
        #expect(zip.items.allSatisfy { $0.crcMatches })

        let markdown = try #require(zip.text("Notes/Dossier de location.md"))
        #expect(markdown.contains("[Contrat de location.pdf](../Fichiers/Contrat%20de%20location.pdf)"))
        #expect(markdown.contains("[Mémo vocal](../Fichiers/M%C3%A9mo%20vocal.m4a)"))
        #expect(markdown.contains("[Visite](../Fichiers/Visite.mp4)"))
        #expect(markdown.contains("[Annonce \\[lien\\]](https://exemple.fr/annonce%281%29)"))
        #expect(markdown.contains("[Café & Thé](https://maps.apple.com/?ll=48.850000,2.350000&q=Caf%C3%A9%20%26%20Th%C3%A9)"))
    }

    @Test("Deux fichiers du même nom ne s'écrasent pas, une note dans un dossier garde le bon chemin")
    func duplicateNamesAndDepth() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(name: "Maison")
        try await services.spaces.save(folder)
        var first = Note(title: "Première", spaceId: folder.id)
        var second = Note(title: "Seconde")
        let one = try #require(try await services.notes.addAttachment(fileAt: try file(Data("un".utf8), named: "plan.pdf"), noteId: first.id))
        let two = try #require(try await services.notes.addAttachment(fileAt: try file(Data("deux".utf8), named: "Plan.PDF"), noteId: second.id))
        first.setBlocks([one.block])
        second.setBlocks([two.block])
        try await services.notes.save(first)
        try await services.notes.save(second)

        let (url, summary) = try await services.export.makeArchive(now: fixed)

        #expect(summary.files == 2)
        let zip = try ZipReader(url: url)
        let files = zip.names.filter { $0.hasPrefix("Fichiers/") }
        #expect(files.count == 2)
        #expect(Set(files.compactMap { name in zip.items.first { $0.name == name }?.data }) == [Data("un".utf8), Data("deux".utf8)])
        let markdown = try #require(zip.text("Notes/Maison/Première.md"))
        #expect(markdown.contains("](../../Fichiers/"))
    }

    @Test("Un fichier absent du disque est omis sans casser la note")
    func missingFileIsSkipped() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Orpheline")
        note.setBlocks([NoteBlock(text: "Avant"), NoteBlock(kind: .file, text: "perdu.pdf", attachmentId: UUID()), NoteBlock(text: "Après")])
        try await services.notes.save(note)

        let (url, summary) = try await services.export.makeArchive(now: fixed)

        #expect(summary.files == 0)
        let markdown = try #require(try ZipReader(url: url).text("Notes/Orpheline.md"))
        #expect(markdown.contains("Avant"))
        #expect(markdown.contains("Après"))
        #expect(!markdown.contains("perdu"))
    }

    @Test("Un gros fichier est écrit par morceaux, sans compression, avec la bonne somme de contrôle")
    func largeFileStreams() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).zip")
        let big = try file(Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) }), named: "gros.bin")
        let writer = try ZipWriter(url: url, modified: fixed)
        try writer.add(path: "Fichiers/gros.bin", fileAt: big)
        try writer.add(path: "après.txt", data: Data("suite".utf8))
        try writer.finish()

        let reader = try ZipReader(url: url)
        #expect(reader.names == ["Fichiers/gros.bin", "après.txt"])
        #expect(reader.items.allSatisfy { $0.crcMatches })
        #expect(reader.items.first { $0.name == "Fichiers/gros.bin" }?.method == 0)
        #expect(reader.items.first { $0.name == "Fichiers/gros.bin" }?.data == (try Data(contentsOf: big)))
        #expect(reader.text("après.txt") == "suite")
    }

    @Test("Le nom d'un fichier n'est pas écrit deux fois")
    func stemDropsMatchingExtension() {
        #expect(ExportService.stem(of: "contrat.pdf", fileExtension: "pdf") == "contrat")
        #expect(ExportService.stem(of: "Contrat.PDF", fileExtension: "pdf") == "Contrat")
        #expect(ExportService.stem(of: "Mémo vocal", fileExtension: "m4a") == "Mémo vocal")
        #expect(ExportService.stem(of: "v1.2 final", fileExtension: "pdf") == "v1.2 final")
    }
}
