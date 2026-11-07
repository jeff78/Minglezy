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

@Suite("Titre, barré, couleur, alignement et cellules : modèle")
struct TextFormatModelTests {
    @Test("Le titre, le barré, la couleur, l'alignement et les cellules mises en forme survivent au JSON")
    func jsonRoundTrip() {
        let blocks = [
            NoteBlock(kind: .title, text: "Mon projet", alignment: .center),
            NoteBlock(
                text: "rouge barré",
                spans: [.init(location: 0, length: 5, color: .red), .init(location: 6, length: 5, style: .strikethrough)],
                alignment: .justified
            ),
            NoteBlock(
                kind: .table,
                cells: [["a", "b\nc"]],
                cellSpans: [[[.init(location: 0, length: 1, style: .bold)], []]]
            ),
        ]
        #expect(NoteContent.decode(NoteContent.encode(blocks)) == blocks)
    }

    @Test("Un alignement ordinaire, une couleur absente et des cellules sans style ne s'écrivent pas")
    func compact() {
        let json = NoteContent.encode([NoteBlock(text: "Salut", spans: [.init(location: 0, length: 2, style: .bold)])])
        #expect(!json.contains("align"))
        #expect(!json.contains("color"))
        #expect(!json.contains("cellSpans"))
    }

    @Test("Une couleur ou un alignement inconnus, venus d'une version plus récente, se lisent sans erreur")
    func unknownValues() {
        let json = #"[{"kind":"paragraph","text":"abc","align":"vertical","spans":[{"at":0,"len":2,"style":1,"color":"turquoise"}]}]"#
        let blocks = NoteContent.decode(json)
        #expect(blocks == [NoteBlock(text: "abc", spans: [.init(location: 0, length: 2, style: .bold)])])
    }

    @Test("Une plage de couleur seule compte, une plage sans style ni couleur non")
    func colorOnlySpan() {
        let spans = NoteBlock.cleaned(
            [
                .init(location: 0, length: 2, color: .red),
                .init(location: 2, length: 2, color: .red),
                .init(location: 4, length: 2),
            ],
            textLength: 6
        )
        #expect(spans == [.init(location: 0, length: 4, color: .red)])
    }

    @Test("Les plages de cellules sans aucun style sont ramenées à rien")
    func cleanedCellSpans() {
        let cells = [["ab", "cd"]]
        #expect(NoteBlock.cleanedCellSpans([[[], []]], cells: cells).isEmpty)
        #expect(NoteBlock.cleanedCellSpans([[[.init(location: 5, length: 2, style: .bold)], []]], cells: cells).isEmpty)
        let kept = NoteBlock.cleanedCellSpans([[[], [.init(location: 0, length: 9, style: .bold)]]], cells: cells)
        #expect(kept == [[[], [.init(location: 0, length: 2, style: .bold)]]])
    }

    @Test("Une cellule sur plusieurs lignes tient sur une ligne du texte brut")
    func plainTextMultilineCell() {
        let blocks = [NoteBlock(kind: .table, cells: [["a\nb", "c"]])]
        #expect(NoteContent.plainText(of: blocks) == "a b c")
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

    @Test("Titre secondaire, liste numérotée, citation et bloc de texte")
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

    @Test("Titre, barré, couleur et alignement")
    func titleStrikeColorAlignment() {
        let markdown = body([
            NoteBlock(kind: .title, text: "Mon projet", alignment: .center),
            NoteBlock(
                text: "un deux trois",
                spans: [.init(location: 3, length: 4, style: .strikethrough), .init(location: 8, length: 5, style: .bold, color: .red)],
                alignment: .trailing
            ),
        ])
        #expect(markdown == "\n# Mon projet\n\nun ~~deux~~ **trois**\n")
    }

    @Test("Une couleur seule n'écrit rien")
    func colorAloneIsDropped() {
        #expect(body([NoteBlock(text: "abc", spans: [.init(location: 0, length: 3, color: .blue)])]) == "\nabc\n")
    }

    @Test("Un tableau avec des cellules sur plusieurs lignes et en gras")
    func richTable() {
        let markdown = body([
            NoteBlock(
                kind: .table,
                cells: [["Nom", "Détail"], ["Léa", "Une ligne\nUne autre"]],
                cellSpans: [[[], []], [[.init(location: 0, length: 3, style: .bold)], []]]
            )
        ])
        #expect(
            markdown == """

                | Nom | Détail |
                | --- | --- |
                | **Léa** | Une ligne<br>Une autre |

                """
        )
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

@Suite("Couleurs de texte")
struct TextColorTests {
    @Test("Une teinte nommée et une couleur libre en hexadécimal sont acceptées, le reste est refusé")
    func parsing() {
        #expect(NoteBlock.TextColor(rawValue: "red") == .red)
        #expect(NoteBlock.TextColor(rawValue: "#ff8000")?.rawValue == "#FF8000")
        #expect(NoteBlock.TextColor(rawValue: "#FF80") == nil)
        #expect(NoteBlock.TextColor(rawValue: "#GGGGGG") == nil)
        #expect(NoteBlock.TextColor(rawValue: "mauve") == nil)
        #expect(NoteBlock.TextColor.presets.allSatisfy { $0.isPreset })
    }

    @Test("Les composantes sont bornées et arrondies")
    func components() throws {
        #expect(NoteBlock.TextColor(red: 2, green: -1, blue: 0.5).rawValue == "#FF0080")
        let rgb = try #require(NoteBlock.TextColor(rawValue: "#00FF00")?.components)
        #expect(rgb.red == 0 && rgb.green == 1 && rgb.blue == 0)
    }

    @Test("Une couleur libre passe par le JSON, une valeur inconnue est ignorée")
    func coding() throws {
        let span = NoteBlock.Span(location: 0, length: 3, color: NoteBlock.TextColor(red: 1, green: 0, blue: 0.5))
        let data = try JSONEncoder().encode(span)
        #expect(String(decoding: data, as: UTF8.self).contains("#FF0080"))
        #expect(try JSONDecoder().decode(NoteBlock.Span.self, from: data) == span)
        let unknown = Data(#"{"at":0,"len":2,"color":"mauve"}"#.utf8)
        #expect(try JSONDecoder().decode(NoteBlock.Span.self, from: unknown).color == nil)
    }
}

@Suite("Mentions dans le contenu d'une note")
struct MentionModelTests {
    @Test("Une mention s'enregistre et se relit, une note sans mention ne change pas de forme")
    func codable() throws {
        let block = NoteBlock(kind: .paragraph, text: "Salut @Camille", spans: [NoteBlock.Span(location: 6, length: 8, mention: "camille")])
        let json = NoteContent.encode([block])
        #expect(json.contains("\"mention\":\"camille\""))
        #expect(NoteContent.decode(json) == [block])

        let plain = NoteContent.encode([NoteBlock(kind: .paragraph, text: "texte", spans: [NoteBlock.Span(location: 0, length: 2, style: .bold)])])
        #expect(!plain.contains("mention"))
    }

    @Test("Deux mentions voisines ne se fondent pas en une, et une mention seule est gardée")
    func cleaning() {
        let spans = [
            NoteBlock.Span(location: 0, length: 4, mention: "a"),
            NoteBlock.Span(location: 4, length: 4, mention: "b"),
            NoteBlock.Span(location: 8, length: 2),
        ]
        let cleaned = NoteBlock.cleaned(spans, textLength: 10)
        #expect(cleaned.count == 2)
        #expect(cleaned.map(\.mention) == ["a", "b"])
    }
}
