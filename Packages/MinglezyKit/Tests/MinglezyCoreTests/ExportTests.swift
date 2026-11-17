import Compression
import CoreGraphics
import Foundation
import GRDB
import ImageIO
import Testing

@testable import MinglezyCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

/// Un lecteur d'archive ZIP minimal, indépendant de l'écrivain, pour vérifier ce qu'il produit.
struct ZipReader {
    struct Item {
        let name: String
        let data: Data
        let method: UInt16
        let crcMatches: Bool
    }

    let items: [Item]

    init(url: URL) throws {
        let bytes = try Data(contentsOf: url)
        func u16(_ offset: Int) -> Int { Int(bytes[offset]) | Int(bytes[offset + 1]) << 8 }
        func u32(_ offset: Int) -> Int { u16(offset) | u16(offset + 2) << 16 }

        // Le répertoire de fin d'archive est dans les derniers octets.
        var end = bytes.count - 22
        while end >= 0, u32(end) != 0x0605_4B50 { end -= 1 }
        try #require(end >= 0)
        let count = u16(end + 10)
        var cursor = u32(end + 16)

        var items: [Item] = []
        for _ in 0..<count {
            try #require(u32(cursor) == 0x0201_4B50)
            let flags = u16(cursor + 8)
            let method = UInt16(u16(cursor + 10))
            let crc = UInt32(u32(cursor + 16))
            let compressedSize = u32(cursor + 20)
            let size = u32(cursor + 24)
            let nameLength = u16(cursor + 28)
            let extraLength = u16(cursor + 30)
            let commentLength = u16(cursor + 32)
            let localOffset = u32(cursor + 42)
            let name = String(bytes: bytes[(cursor + 46)..<(cursor + 46 + nameLength)], encoding: .utf8) ?? ""
            try #require(flags & 0x0800 != 0, "Les noms doivent être déclarés en UTF-8")

            // L'en-tête local répète le nom : les données viennent juste après.
            let localName = u16(localOffset + 26)
            let localExtra = u16(localOffset + 28)
            let start = localOffset + 30 + localName + localExtra
            let stored = bytes[start..<(start + compressedSize)]

            var data: Data
            if method == 0 {
                data = Data(stored)
            } else {
                var output = Data(count: max(size, 1))
                let written = output.withUnsafeMutableBytes { destination -> Int in
                    Data(stored).withUnsafeBytes { source -> Int in
                        guard let target = destination.bindMemory(to: UInt8.self).baseAddress,
                            let input = source.bindMemory(to: UInt8.self).baseAddress
                        else { return 0 }
                        return compression_decode_buffer(target, size, input, compressedSize, nil, COMPRESSION_ZLIB)
                    }
                }
                try #require(written == size)
                data = output.prefix(size)
            }
            items.append(Item(name: name, data: data, method: method, crcMatches: CRC32.checksum(data) == crc && data.count == size))
            cursor += 46 + nameLength + extraLength + commentLength
        }
        self.items = items
    }

    func text(_ name: String) -> String? {
        items.first { $0.name == name }.flatMap { String(bytes: $0.data, encoding: .utf8) }
    }

    var names: [String] { items.map(\.name).sorted() }
}

@Suite("Archive ZIP")
struct ZipWriterTests {
    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).zip")
    }

    @Test("Le CRC-32 de « 123456789 » est la valeur de référence")
    func crcReference() {
        #expect(CRC32.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
        #expect(CRC32.checksum(Data()) == 0)
    }

    @Test("Une archive se relit : noms, contenus et sommes de contrôle")
    func roundTrip() throws {
        let url = temporaryURL()
        let writer = try ZipWriter(url: url, modified: fixed)
        let long = Data(String(repeating: "Bonjour le monde. ", count: 200).utf8)
        let random = Data((0..<500).map { _ in UInt8.random(in: 0...255) })
        try writer.add(path: "Notes/Idée.md", data: long)
        try writer.add(path: "Images/a.jpg", data: random)
        try writer.add(path: "vide.txt", data: Data())
        try writer.finish()

        let reader = try ZipReader(url: url)
        #expect(reader.names == ["Images/a.jpg", "Notes/Idée.md", "vide.txt"])
        #expect(reader.items.allSatisfy { $0.crcMatches })
        #expect(reader.items.first { $0.name == "Notes/Idée.md" }?.data == long)
        #expect(reader.items.first { $0.name == "Images/a.jpg" }?.data == random)
        // Le texte répétitif est compressé, les octets aléatoires sont stockés tels quels.
        #expect(reader.items.first { $0.name == "Notes/Idée.md" }?.method == 8)
        #expect(reader.items.first { $0.name == "Images/a.jpg" }?.method == 0)
        #expect(try Data(contentsOf: url).count < long.count)
    }

    @Test("Une archive vide est valide")
    func emptyArchive() throws {
        let url = temporaryURL()
        let writer = try ZipWriter(url: url)
        try writer.finish()
        #expect(try ZipReader(url: url).items.isEmpty)
    }
}

@Suite("Markdown des notes")
struct NoteMarkdownTests {
    private func note(_ title: String, _ blocks: [NoteBlock], favorite: Bool = false) -> Note {
        var note = Note(title: title, isFavorite: favorite, now: fixed)
        note.setBlocks(blocks)
        return note
    }

    @Test("Chaque sorte de bloc a sa forme Markdown")
    func blocks() {
        let imageId = UUID()
        let markdown = NoteMarkdown.render(
            note(
                "Plan",
                [
                    NoteBlock(kind: .paragraph, text: "Introduction"),
                    NoteBlock(kind: .heading, text: "Courses"),
                    NoteBlock(kind: .bullet, text: "Pain"),
                    NoteBlock(kind: .bullet, text: "Lait"),
                    NoteBlock(kind: .checkbox, text: "Appeler", isChecked: false),
                    NoteBlock(kind: .checkbox, text: "Payer", isChecked: true),
                    NoteBlock(kind: .image, attachmentId: imageId),
                    NoteBlock(kind: .paragraph, text: "Fin"),
                ]
            )
        ) { id in id == imageId ? "../Images/photo.jpg" : nil }

        let body = markdown.components(separatedBy: "---\n").last ?? ""
        #expect(
            body == """

                # Plan

                Introduction

                ## Courses

                - Pain
                - Lait
                - [ ] Appeler
                - [x] Payer

                ![](../Images/photo.jpg)

                Fin

                """
        )
    }

    @Test("Les métadonnées sont en tête, le favori seulement s'il l'est")
    func frontMatter() {
        let plain = NoteMarkdown.render(note("A", [NoteBlock(text: "x")])) { _ in nil }
        #expect(plain.hasPrefix("---\ncreated: "))
        #expect(!plain.contains("favorite"))
        let favorite = NoteMarkdown.render(note("A", [NoteBlock(text: "x")], favorite: true)) { _ in nil }
        #expect(favorite.contains("favorite: true"))
    }

    @Test("Une image manquante est omise sans casser la note")
    func missingImage() {
        let markdown = NoteMarkdown.render(note("A", [NoteBlock(kind: .image, attachmentId: UUID()), NoteBlock(text: "x")])) { _ in nil }
        #expect(!markdown.contains("!["))
        #expect(markdown.contains("x"))
    }

    @Test("Un texte qui ressemble à du Markdown garde sa forme de texte")
    func escapesLineStart() {
        #expect(NoteMarkdown.escapeLineStart("# pas un titre") == "\\# pas un titre")
        #expect(NoteMarkdown.escapeLineStart("- pas une puce") == "\\- pas une puce")
        #expect(NoteMarkdown.escapeLineStart("1. pas une liste") == "\\1. pas une liste")
        #expect(NoteMarkdown.escapeLineStart("2030 était loin") == "2030 était loin")
        #expect(NoteMarkdown.escapeLineStart("Normal") == "Normal")
    }

    @Test("Une note sans titre commence directement par son texte")
    func untitled() {
        let markdown = NoteMarkdown.render(note("", [NoteBlock(text: "Juste du texte")])) { _ in nil }
        #expect(!markdown.contains("# "))
        #expect(markdown.contains("Juste du texte"))
    }
}

@Suite("Export des tâches")
struct TaskExportTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    @Test("Le CSV protège les virgules, guillemets et retours à la ligne")
    func csvQuoting() {
        #expect(TaskExport.quote("simple") == "simple")
        #expect(TaskExport.quote("a, b") == "\"a, b\"")
        #expect(TaskExport.quote("dit \"oui\"") == "\"dit \"\"oui\"\"\"")
        #expect(TaskExport.quote("deux\nlignes") == "\"deux\nlignes\"")
    }

    @Test("Le CSV a un en-tête, la marque UTF-8 et une ligne par tâche")
    func csv() {
        let space = Space(name: "Voyage", now: fixed)
        var done = TaskItem(
            title: "Réserver, vite",
            details: "Train \"direct\"",
            priority: .high,
            spaceId: space.id,
            isFavorite: true,
            now: fixed
        )
        done.status = .done
        done.completedAt = fixed
        let open = TaskItem(title: "Valise", dueAt: calendar.startOfDay(for: fixed), now: fixed)

        let csv = TaskExport.csv(
            [done, open], locale: Locale(identifier: "en_US"), spaceName: { $0 == space.id ? space.name : nil }, noteTitle: { _ in nil })
        let lines = csv.components(separatedBy: "\r\n")
        let header = "titre,details,echeance,rappel,priorite,statut,termine_le,dossier,note_d_origine,favori,repetition,liste,rappels_en_plus,heure,duree_minutes"
        #expect(csv.hasPrefix("\u{FEFF}" + header + "\r\n"))
        #expect(lines[1].hasPrefix("\"Réserver, vite\",\"Train \"\"direct\"\"\",,,haute,terminee,"))
        #expect(lines[1].hasSuffix(",Voyage,,oui,,,,,"))
        #expect(lines[2] == "Valise,,\(ExportDates.day(fixed)),,aucune,a_faire,,,,non,,,,,")
    }

    @Test("Le Markdown sépare les tâches à faire et terminées")
    func markdown() {
        var done = TaskItem(title: "Fait", now: fixed)
        done.status = .done
        let open = TaskItem(title: "À faire", dueAt: fixed, priority: .medium, now: fixed)
        let markdown = TaskExport.markdown([open, done]) { _ in nil }
        #expect(markdown.contains("## À faire\n\n- [ ] À faire (échéance \(ExportDates.day(fixed)), priorité moyenne)"))
        #expect(markdown.contains("## Terminées\n\n- [x] Fait"))
    }

    @Test("Sans tâche, le fichier le dit")
    func empty() {
        #expect(TaskExport.markdown([]) { _ in nil }.contains("Aucune tâche."))
    }

    @Test("Une échéance reste le bon jour, quel que soit le fuseau")
    func dayIsLocal() {
        var paris = Calendar(identifier: .gregorian)
        paris.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        let midnightParis = paris.date(from: DateComponents(year: 2030, month: 5, day: 14)) ?? fixed
        #expect(ExportDates.day(midnightParis, calendar: paris) == "2030-05-14")
    }
}

@Suite("Noms de fichiers de l'export")
struct ExportPathsTests {
    @Test("Les caractères interdits, les points en tête et les noms vides sont réglés")
    func cleaning() {
        #expect(ExportPaths.clean("a/b:c*d?e", fallback: "x") == "a-b-c-d-e")
        #expect(ExportPaths.clean("..caché", fallback: "x") == "caché")
        #expect(ExportPaths.clean("   ", fallback: "Sans titre") == "Sans titre")
        #expect(ExportPaths.clean(String(repeating: "a", count: 300), fallback: "x").count == 80)
    }

    @Test("Les doublons, même de casse différente, reçoivent un numéro")
    func uniqueness() {
        var taken: Set<String> = []
        #expect(ExportPaths.unique("Idée", ext: ".md", taken: &taken) == "Idée.md")
        #expect(ExportPaths.unique("Idée", ext: ".md", taken: &taken) == "Idée 2.md")
        #expect(ExportPaths.unique("IDÉE", ext: ".md", taken: &taken) == "IDÉE 3.md")
    }
}

@Suite("Export complet")
struct ExportServiceTests {
    private func sampleJPEG() -> Data {
        let context = CGContext(
            data: nil,
            width: 8,
            height: 8,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.setFillColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 1)
        context?.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let output = NSMutableData()
        if let image = context?.makeImage(), let destination = CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
        }
        return output as Data
    }

    private func note(_ title: String, _ text: String, in space: Space? = nil) -> Note {
        var note = Note(title: title, spaceId: space?.id, now: fixed)
        note.setBlocks([NoteBlock(text: text)])
        return note
    }

    @Test("L'archive reprend l'arborescence des espaces, les images et les tâches")
    func fullExport() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(name: "Maison", now: fixed)
        let subfolder = Space(name: "Cuisine", parentId: folder.id, now: fixed)
        try await services.spaces.save(folder)
        try await services.spaces.save(subfolder)

        try await services.notes.save(note("Courses", "Pain et lait"))
        try await services.notes.save(note("Devis", "Trois offres", in: folder))
        var photoNote = note("Plan", "Voir la photo", in: subfolder)
        try await services.notes.save(photoNote)
        let imageId = try #require(try await services.notes.addImage(sampleJPEG(), noteId: photoNote.id))
        photoNote.setBlocks([NoteBlock(text: "Voir la photo"), NoteBlock(kind: .image, attachmentId: imageId)])
        try await services.notes.save(photoNote)
        try await services.tasks.save(TaskItem(title: "Appeler l'artisan", spaceId: subfolder.id, now: fixed))

        let trashed = note("Supprimée", "Ne doit pas sortir")
        try await services.notes.save(trashed)
        try await services.notes.trash(id: trashed.id)
        try await services.notes.save(Note(now: fixed))  // une note vide

        let (url, summary) = try await services.export.makeArchive(now: fixed, locale: Locale(identifier: "en_US"))
        #expect(summary == ExportSummary(notes: 3, tasks: 1, images: 1))
        #expect(url.lastPathComponent.hasPrefix("Minglezy-20"))

        let zip = try ZipReader(url: url)
        let imageName = "Images/\(imageId.uuidString).jpg"
        #expect(
            zip.names
                == [
                    imageName, "Notes/Courses.md", "Notes/Maison/Cuisine/Plan.md", "Notes/Maison/Devis.md", "Taches.csv", "Taches.md",
                ].sorted()
        )
        #expect(zip.items.allSatisfy { $0.crcMatches })
        #expect(zip.text("Notes/Courses.md")?.contains("Pain et lait") == true)
        // Le dossier Cuisine est dans le dossier Maison : l'image est deux niveaux plus haut que « Notes/Maison/Cuisine ».
        #expect(zip.text("Notes/Maison/Cuisine/Plan.md")?.contains("![](../../../Images/\(imageId.uuidString).jpg)") == true)
        #expect(zip.items.first { $0.name == imageName }?.data == services.attachments.data(for: imageId))
        #expect(zip.text("Taches.csv")?.contains("Appeler l'artisan") == true)
        #expect(zip.text("Taches.csv")?.contains(",Cuisine,") == true)
        #expect(zip.names.allSatisfy { !$0.contains("Supprimée") })
    }

    @Test("Deux notes de même titre ne s'écrasent pas")
    func duplicateTitles() async throws {
        let services = try AppServices.inMemory()
        try await services.notes.save(note("Idée", "Première"))
        try await services.notes.save(note("Idée", "Seconde"))
        let (url, _) = try await services.export.makeArchive(now: fixed)
        let zip = try ZipReader(url: url)
        #expect(zip.names.filter { $0.hasPrefix("Notes/") } == ["Notes/Idée 2.md", "Notes/Idée.md"])
    }

    @Test("Une note dans un espace disparu va à la racine des notes")
    func orphanSpace() async throws {
        let services = try AppServices.inMemory()
        let gone = Space(name: "Disparu", now: fixed)
        try await services.notes.save(note("Orpheline", "Texte", in: gone))
        let (url, _) = try await services.export.makeArchive(now: fixed)
        #expect(try ZipReader(url: url).names.contains("Notes/Orpheline.md"))
    }

    @Test("Sans aucune donnée, l'archive contient quand même les fichiers de tâches")
    func emptyDatabase() async throws {
        let services = try AppServices.inMemory()
        let (url, summary) = try await services.export.makeArchive(now: fixed)
        #expect(summary == ExportSummary(notes: 0, tasks: 0, images: 0))
        #expect(try ZipReader(url: url).names == ["Taches.csv", "Taches.md"])
    }
}

@Suite("Dates de l'export dans tous les calendriers (D147)")
struct ExportCalendarTests {
    @Test("Une année hors du format zip ne fait pas planter l'export")
    func zipDateOutOfRangeDoesNotCrash() {
        // 2300 donne 320 ans après 1980, plus que les 7 bits du format : c'est ce que donnait le calendrier bouddhiste (2569).
        let far = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2300, month: 6, day: 1))!
        let (_, date) = ZipWriter.dosDateTime(far)
        #expect(date >> 9 == 127)
    }

    @Test("Le jour s'écrit en grégorien")
    func dayIsGregorian() {
        let date = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 11, day: 10, hour: 12))!
        #expect(ExportDates.day(date) == "2026-11-10")
        #expect(ExportDates.gregorian.identifier == .gregorian)
    }
}

@Suite("Blocs illisibles et plages forgées (D147)")
struct UnreadableBlockTests {
    @Test("Un bloc illisible est écarté seul, et la note est dite incomplète")
    func unreadableBlockIsDroppedAlone() {
        let json = #"[{"kind":"paragraph","text":"Gardé"},{"kind":"paragraph","text":5},{"kind":"futur","text":"Plus tard"}]"#
        let blocks = NoteContent.decode(json)
        #expect(blocks.map(\.text).contains("Gardé"))
        #expect(!NoteContent.isFullyReadable(json))
        #expect(NoteContent.isFullyReadable(#"[{"kind":"paragraph","text":"Gardé"}]"#))
        #expect(NoteContent.isFullyReadable("[]"))
    }

    @Test("Une plage qui déborde ne fait pas planter")
    func overflowingSpanDoesNotCrash() {
        let span = NoteBlock.Span(location: .max, length: 1, style: [.bold])
        #expect(NoteBlock.cleaned([span], textLength: 3).isEmpty)
    }
}
