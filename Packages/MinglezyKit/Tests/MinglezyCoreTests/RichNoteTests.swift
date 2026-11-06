import Foundation
import GRDB
import Testing

@testable import MinglezyCore

private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

@Suite("Blocs riches : modèle")
struct RichBlockModelTests {
    @Test("Les nouveaux genres, les styles et les tableaux survivent au JSON")
    func jsonRoundTrip() {
        let blocks = [
            NoteBlock(kind: .subheading, text: "Détail"),
            NoteBlock(kind: .numbered, text: "Premier"),
            NoteBlock(kind: .quote, text: "Une phrase"),
            NoteBlock(kind: .monospaced, text: "ls -la"),
            NoteBlock(
                kind: .paragraph,
                text: "Gras et italique",
                spans: [
                    .init(location: 0, length: 4, style: .bold),
                    .init(location: 8, length: 8, style: [.italic, .underline]),
                ]
            ),
            NoteBlock(kind: .table, cells: [["Nom", "Âge"], ["Léa", "7"]]),
        ]
        #expect(NoteContent.decode(NoteContent.encode(blocks)) == blocks)
    }

    @Test("Une note écrite avant les styles et les tableaux se lit toujours")
    func oldJSONStillDecodes() {
        let blocks = NoteContent.decode(#"[{"kind":"heading","text":"Plan"},{"kind":"bullet","text":"Pain"}]"#)
        #expect(blocks == [NoteBlock(kind: .heading, text: "Plan"), NoteBlock(kind: .bullet, text: "Pain")])
        #expect(blocks.allSatisfy { $0.spans.isEmpty && $0.cells.isEmpty })
    }

    @Test("Un bloc sans style ni tableau n'écrit ni l'un ni l'autre")
    func plainBlockStaysCompact() {
        let json = NoteContent.encode([NoteBlock(text: "Salut")])
        #expect(!json.contains("spans"))
        #expect(!json.contains("cells"))
    }

    @Test("Les plages de style sont recoupées au texte, triées et fusionnées")
    func cleanedSpans() {
        let spans = NoteBlock.cleaned(
            [
                .init(location: 5, length: 100, style: .bold),
                .init(location: 0, length: 3, style: .bold),
                .init(location: 3, length: 2, style: .bold),
                .init(location: 2, length: 0, style: .italic),
                .init(location: 1, length: 2, style: []),
                .init(location: 50, length: 4, style: .bold),
            ],
            textLength: 10
        )
        #expect(spans == [.init(location: 0, length: 10, style: .bold)])
    }

    @Test("Un tableau compte comme du contenu, même sans texte")
    func tableIsContent() {
        let blocks = NoteContent.normalized([NoteBlock.table(), NoteBlock()])
        #expect(blocks.count == 1)
        #expect(!NoteBlock.table().isBlank)
    }

    @Test("Le texte brut contient les cellules, une ligne de tableau par ligne")
    func plainTextHasCells() {
        let blocks = [
            NoteBlock(text: "Avant"),
            NoteBlock(kind: .table, cells: [["Nom", "Âge"], ["Léa", ""]]),
            NoteBlock(kind: .quote, text: "Après"),
        ]
        #expect(NoteContent.plainText(of: blocks) == "Avant\nNom Âge\nLéa\nAprès")
    }

    @Test("Un nouveau tableau a au moins une ligne et une colonne")
    func tableShape() {
        #expect(NoteBlock.table().cells == [["", ""], ["", ""]])
        #expect(NoteBlock.table(rows: 0, columns: 0).cells == [[""]])
    }
}

@Suite("Blocs riches : Markdown")
struct RichBlockMarkdownTests {
    private func body(_ blocks: [NoteBlock]) -> String {
        var note = Note(title: "", now: fixed)
        note.setBlocks(blocks)
        let markdown = NoteMarkdown.render(note) { _ in nil }
        return markdown.components(separatedBy: "---\n").last ?? ""
    }

    @Test("Sous-intertitre, liste numérotée, citation et bloc de texte")
    func newKinds() {
        let markdown = body([
            NoteBlock(kind: .subheading, text: "Détail"),
            NoteBlock(kind: .numbered, text: "Un"),
            NoteBlock(kind: .numbered, text: "Deux"),
            NoteBlock(kind: .paragraph, text: "Coupure"),
            NoteBlock(kind: .numbered, text: "Encore un"),
            NoteBlock(kind: .quote, text: "Première"),
            NoteBlock(kind: .quote, text: "Seconde"),
            NoteBlock(kind: .monospaced, text: "let a = 1"),
            NoteBlock(kind: .monospaced, text: "let b = 2"),
        ])
        #expect(
            markdown == """

                ### Détail

                1. Un
                2. Deux

                Coupure

                1. Encore un

                > Première
                >
                > Seconde

                ```
                let a = 1
                let b = 2
                ```

                """
        )
    }

    @Test("Une liste numérotée, une puce puis un numéro restent des listes séparées par genre")
    func numberingRestartsAfterOtherKinds() {
        let markdown = body([
            NoteBlock(kind: .numbered, text: "A"),
            NoteBlock(kind: .bullet, text: "B"),
            NoteBlock(kind: .numbered, text: "C"),
        ])
        #expect(markdown.contains("1. A\n- B\n1. C"))
    }

    @Test("Un tableau devient un tableau Markdown, la première ligne en en-tête")
    func table() {
        let markdown = body([NoteBlock(kind: .table, cells: [["Nom", "Âge"], ["Léa", "7"], ["a|b"]])])
        #expect(
            markdown == """

                | Nom | Âge |
                | --- | --- |
                | Léa | 7 |
                | a\\|b |  |

                """
        )
    }

    @Test("Gras, italique et souligné")
    func inlineStyles() {
        let markdown = body([
            NoteBlock(
                text: "un deux trois quatre",
                spans: [
                    .init(location: 3, length: 4, style: .bold),
                    .init(location: 8, length: 5, style: .italic),
                    .init(location: 14, length: 6, style: [.bold, .italic, .underline]),
                ]
            )
        ])
        #expect(markdown == "\nun **deux** *trois* ***<u>quatre</u>***\n")
    }

    @Test("Les espaces au bord d'une plage restent dehors")
    func spacesStayOutsideMarkers() {
        let markdown = body([NoteBlock(text: "a b c", spans: [.init(location: 1, length: 3, style: .bold)])])
        #expect(markdown.contains("a **b** c"))
    }

    @Test("Un paragraphe gras qui commence par une étoile garde sa forme de texte")
    func escapeKeepsBold() {
        let markdown = body([NoteBlock(text: "- tiret", spans: [.init(location: 0, length: 7, style: .bold)])])
        #expect(markdown.contains("\\**- tiret**"))
    }

    @Test("Une plage de style hors du texte est ignorée")
    func spanOutsideText() {
        let markdown = body([NoteBlock(text: "abc", spans: [.init(location: 10, length: 4, style: .bold)])])
        #expect(markdown == "\nabc\n")
    }
}

@Suite("Dupliquer une note")
struct DuplicateNoteTests {
    @Test("La copie a un nouvel identifiant, son titre, son contenu et son dossier, sans être en favori")
    func copy() async throws {
        let services = try AppServices.inMemory()
        let space = Space(name: "Maison")
        try await services.spaces.save(space)
        var note = Note(title: "Courses", spaceId: space.id, isFavorite: true)
        note.setBlocks([NoteBlock(kind: .heading, text: "Samedi"), NoteBlock(kind: .table, cells: [["a", "b"]])])
        try await services.notes.save(note)

        let copy = try #require(try await services.notes.duplicate(id: note.id))
        #expect(copy.id != note.id)
        #expect(copy.title == "Courses (copie)")
        #expect(copy.spaceId == space.id)
        #expect(copy.blockList == note.blockList)
        #expect(!copy.isFavorite)
        #expect(try await services.notes.note(id: note.id)?.isFavorite == true)
        #expect(try await services.database.reader.read { try Note.fetchCount($0) } == 2)
    }

    @Test("Une note sans titre reste sans titre")
    func untitled() async throws {
        let services = try AppServices.inMemory()
        var note = Note()
        note.setBlocks([NoteBlock(text: "Idée")])
        try await services.notes.save(note)
        let copy = try #require(try await services.notes.duplicate(id: note.id))
        #expect(copy.title.isEmpty)
    }

    @Test("Les images sont copiées et la copie ne partage pas la tâche d'une case")
    func imagesAndLinks() async throws {
        let services = try AppServices.inMemory()
        let note = Note(title: "Photos")
        let imageId = UUID()
        let taskId = UUID()
        try services.attachments.write(Data("octets".utf8), id: imageId)
        try await services.database.writer.write { db in
            var stored = note
            stored.setBlocks([
                NoteBlock(kind: .image, attachmentId: imageId),
                NoteBlock(kind: .checkbox, text: "Appeler", taskId: taskId),
            ])
            try stored.insert(db)
            try Attachment(
                id: imageId,
                noteId: note.id,
                localFileName: services.attachments.fileName(for: imageId),
                mimeType: "image/jpeg"
            ).insert(db)
        }

        let copy = try #require(try await services.notes.duplicate(id: note.id))
        let blocks = copy.blockList
        let newImage = try #require(blocks.first?.attachmentId)
        #expect(newImage != imageId)
        #expect(services.attachments.data(for: newImage) == Data("octets".utf8))
        #expect(blocks.last?.taskId == nil)
        #expect(blocks.last?.text == "Appeler")
        // La note d'origine garde son image et sa tâche.
        let original = try #require(try await services.notes.note(id: note.id)).blockList
        #expect(original.first?.attachmentId == imageId)
        #expect(original.last?.taskId == taskId)
    }

    @Test("Une note supprimée ou inconnue ne se duplique pas")
    func missingOrTrashed() async throws {
        let services = try AppServices.inMemory()
        let note = Note(title: "À jeter")
        try await services.notes.save(note)
        try await services.notes.trash(id: note.id)
        #expect(try await services.notes.duplicate(id: note.id) == nil)
        #expect(try await services.notes.duplicate(id: UUID()) == nil)
    }
}
