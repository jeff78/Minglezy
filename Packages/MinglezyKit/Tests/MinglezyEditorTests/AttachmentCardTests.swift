import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

@MainActor
private func makeEngine(_ blocks: [NoteBlock] = [], media: EditorMedia = .none) -> BlockEditorEngine {
    let engine = BlockEditorEngine(media: media)
    engine.load(blocks)
    return engine
}

@MainActor
private func cards(in engine: BlockEditorEngine) -> [CardAttachment] {
    var found: [CardAttachment] = []
    let storage = engine.textView.textStorage
    storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
        if let card = value as? CardAttachment { found.append(card) }
    }
    return found
}

private let sampleBlocks = [
    NoteBlock(text: "Avant"),
    NoteBlock(kind: .video, text: "Balade", attachmentId: UUID()),
    NoteBlock(kind: .audio, text: "Mémo", attachmentId: UUID()),
    NoteBlock(kind: .file, text: "Contrat.pdf", attachmentId: UUID()),
    NoteBlock(kind: .link, text: "Apple", url: "https://www.apple.com/fr/"),
    NoteBlock(kind: .place, text: "Tour Eiffel", latitude: 48.8584, longitude: 2.2945),
    NoteBlock(text: "Après"),
]

@MainActor
@Suite("Cartes des pièces jointes")
struct AttachmentCardTests {
    @Test("Vidéo, son, fichier, lien et lieu sont relus à l'identique")
    func loadAndReadBack() {
        let engine = makeEngine(sampleBlocks)
        #expect(engine.currentBlocks() == sampleBlocks)
        #expect(cards(in: engine).count == 5)
    }

    @Test("Une note qui finit par une pièce jointe garde un paragraphe pour continuer")
    func trailingParagraph() {
        let engine = makeEngine([NoteBlock(text: "Avant"), NoteBlock(kind: .link, text: "Apple", url: "https://apple.com")])
        #expect(engine.currentBlocks().last == NoteBlock(kind: .paragraph))
    }

    @Test("Insérer une pièce jointe la place après le paragraphe du curseur")
    func insertAfterCaret() {
        let engine = makeEngine([NoteBlock(text: "Un"), NoteBlock(text: "Deux")])
        engine.textView.selectedRange = NSRange(location: 1, length: 0)
        let block = NoteBlock(kind: .file, text: "Plan.pdf", attachmentId: UUID())

        engine.insertAttachment(block)

        #expect(engine.currentBlocks() == [NoteBlock(text: "Un"), block, NoteBlock(text: "Deux")])
    }

    @Test("Dans une note vide, la pièce jointe prend la place et laisse un paragraphe")
    func insertInEmptyNote() {
        let engine = makeEngine()
        let block = NoteBlock(kind: .place, text: "Ici", latitude: 1, longitude: 2)

        engine.insertAttachment(block)

        #expect(engine.currentBlocks() == [block, NoteBlock(kind: .paragraph)])
    }

    @Test("Une image ou un tableau ne passent pas par cette porte")
    func onlyCardsAreAccepted() {
        let engine = makeEngine([NoteBlock(text: "Un")])
        engine.insertAttachment(NoteBlock(kind: .image, attachmentId: UUID()))
        engine.insertAttachment(NoteBlock.table())
        engine.insertAttachment(NoteBlock(text: "texte"))
        #expect(engine.currentBlocks() == [NoteBlock(text: "Un")])
    }

    @Test("Retour arrière au début du paragraphe qui suit supprime la pièce jointe")
    func backspaceAfterCard() {
        let engine = makeEngine(sampleBlocks)
        let textView = engine.textView
        let storage = textView.textStorage
        let linkRange = (storage.string as NSString).range(of: "\u{FFFC}", options: [], range: NSRange(location: 0, length: storage.length))
        #expect(linkRange.location != NSNotFound)
        // Le curseur au début du paragraphe de la deuxième pièce jointe, juste après la première.
        var starts: [Int] = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            if value is CardAttachment { starts.append(range.location) }
        }
        let afterVideo = starts[0] + 2
        textView.selectedRange = NSRange(location: afterVideo, length: 0)
        let range = NSRange(location: afterVideo - 1, length: 1)

        #expect(engine.textView(textView, shouldChangeTextIn: range, replacementText: "") == false)

        let remaining = engine.currentBlocks()
        #expect(!remaining.contains { $0.kind == .video })
        #expect(remaining.count == sampleBlocks.count - 1)
    }

    @Test("Supprimer par le menu retire seulement cette carte")
    func deleteOneCard() throws {
        let engine = makeEngine(sampleBlocks)
        let card = try #require(cards(in: engine).first { $0.block.kind == .file })

        card.onDelete?(card)

        let blocks = engine.currentBlocks()
        #expect(blocks.count == sampleBlocks.count - 1)
        #expect(!blocks.contains { $0.kind == .file })
        #expect(blocks.contains { $0.kind == .video })
        #expect(blocks.contains { $0.kind == .link })
    }

    @Test("Un style de texte appliqué sur une pièce jointe ne la touche pas")
    func formattingIgnoresCards() throws {
        let engine = makeEngine([NoteBlock(kind: .file, text: "Plan.pdf", attachmentId: UUID()), NoteBlock(text: "Après")])
        engine.textView.selectedRange = NSRange(location: 0, length: 1)
        engine.toggle(.bullet)
        #expect(engine.currentBlocks().first?.kind == .file)
    }

    @Test("Du texte collé contre une pièce jointe est gardé dans son propre paragraphe")
    func pastedTextIsKept() {
        let engine = makeEngine([NoteBlock(kind: .link, text: "Apple", url: "https://apple.com"), NoteBlock(text: "Fin")])
        let storage = engine.textView.textStorage
        storage.insert(NSAttributedString(string: "collé"), at: 1)
        let blocks = engine.currentBlocks()
        #expect(blocks.first?.kind == .link)
        #expect(blocks.dropFirst().first == NoteBlock(kind: .paragraph, text: "collé"))
    }

    @Test("Un toucher ouvre la carte, sauf un son qui se lit sur place")
    func tapOpens() throws {
        let engine = makeEngine(sampleBlocks)
        var opened: [NoteBlock.Kind] = []
        engine.onOpenAttachment = { opened.append($0.kind) }
        for card in cards(in: engine) {
            CardView(attachment: card).perform(NSSelectorFromString("tapped"))
        }
        #expect(opened == [.video, .file, .link, .place])
    }

    @Test("Une carte dont le fichier manque ne s'ouvre pas et le dit")
    func unavailableCard() throws {
        let media = EditorMedia(
            card: { AttachmentCardContent(title: $0.text, subtitle: "Pas sur cet iPhone", symbol: "doc", isUnavailable: true) },
            thumbnail: { _ in nil },
            audioURL: { _ in nil }
        )
        let engine = makeEngine([NoteBlock(kind: .file, text: "Absent.pdf", attachmentId: UUID())], media: media)
        var opened = 0
        engine.onOpenAttachment = { _ in opened += 1 }
        let card = try #require(cards(in: engine).first)
        let view = CardView(attachment: card)

        view.perform(NSSelectorFromString("tapped"))

        #expect(opened == 0)
        #expect(view.accessibilityLabel == "Absent.pdf, Pas sur cet iPhone")
    }

    @Test("L'étiquette VoiceOver reprend le titre et le détail, et propose de supprimer")
    func accessibility() throws {
        let media = EditorMedia(
            card: { AttachmentCardContent(title: $0.text, subtitle: "PDF · 2 pages · 1,2 Mo", symbol: "doc") },
            thumbnail: { _ in nil },
            audioURL: { _ in nil }
        )
        let engine = makeEngine([NoteBlock(kind: .file, text: "Contrat.pdf", attachmentId: UUID())], media: media)
        let view = CardView(attachment: try #require(cards(in: engine).first))
        #expect(view.accessibilityLabel == "Contrat.pdf, PDF · 2 pages · 1,2 Mo")
        #expect(view.accessibilityTraits.contains(.button))
        #expect(view.accessibilityCustomActions?.count == 1)
        #expect(view.accessibilityIdentifier == "note.attachment.file")
    }

    @Test("Les cartes ont la hauteur de leur contenu : large pour une vidéo et un lieu, une ligne pour le reste")
    func metrics() {
        #expect(CardMetrics.height(kind: .file, width: 320) == CardMetrics.compactHeight)
        #expect(CardMetrics.height(kind: .link, width: 320) == CardMetrics.compactHeight)
        #expect(CardMetrics.height(kind: .video, width: 320) > CardMetrics.compactHeight * 2)
        #expect(CardMetrics.height(kind: .place, width: 320) == CardMetrics.height(kind: .video, width: 320))
        #expect(CardMetrics.previewHeight(width: 2_000) == 220)
    }

    @Test("La carte d'un dessin a la hauteur de son papier, entre un minimum et un maximum")
    func drawingMetrics() {
        #expect(CardMetrics.isWide(.drawing))
        #expect(CardMetrics.previewHeight(kind: .drawing, width: 2_000) == 280)
        #expect(CardMetrics.previewHeight(kind: .video, width: 2_000) == 220)

        func card(_ width: Int?, _ height: Int?) -> NoteBlock { NoteBlock(kind: .drawing, attachmentId: UUID(), width: width, height: height) }
        // Un papier deux fois plus large que haut : la carte est deux fois plus large que haute.
        #expect(CardMetrics.drawingHeight(of: card(400, 200), width: 320) == 160)
        // Un papier carré.
        #expect(CardMetrics.drawingHeight(of: card(300, 300), width: 320) == 320)
        // Trop plat et trop haut : bornés.
        #expect(CardMetrics.drawingHeight(of: card(1_000, 20), width: 320) == 96)
        #expect(CardMetrics.drawingHeight(of: card(100, 900), width: 320) == 400)
        // Sans taille (dessin plus ancien, ou vide), ou avec une taille absurde : la forme presque carrée d'avant.
        #expect(CardMetrics.drawingHeight(of: card(nil, nil), width: 320) == CardMetrics.previewHeight(kind: .drawing, width: 320))
        #expect(CardMetrics.drawingHeight(of: card(0, 0), width: 320) == CardMetrics.previewHeight(kind: .drawing, width: 320))
    }

    @Test("Un dessin sur l'iPhone est son papier seul, sans légende ; absent, il tient sur une ligne")
    func bareDrawing() {
        let block = NoteBlock(kind: .drawing, attachmentId: UUID(), width: 400, height: 200)
        #expect(CardMetrics.isBareDrawing(block, isUnavailable: false))
        #expect(!CardMetrics.isBareDrawing(block, isUnavailable: true))
        #expect(!CardMetrics.isBareDrawing(NoteBlock(kind: .file, attachmentId: UUID()), isUnavailable: false))
        #expect(CardMetrics.height(of: block, isUnavailable: false, width: 320) == 160)
        #expect(CardMetrics.height(of: block, isUnavailable: true, width: 320) == CardMetrics.compactHeight)
        // Les autres genres gardent leur hauteur.
        let video = NoteBlock(kind: .video, attachmentId: UUID())
        #expect(CardMetrics.height(of: video, isUnavailable: false, width: 320) == CardMetrics.height(kind: .video, width: 320))
    }

    @Test("Un dessin est relu à l'identique, dans son propre paragraphe")
    func drawingRoundTrip() {
        let drawing = NoteBlock(kind: .drawing, attachmentId: UUID())
        let blocks = [NoteBlock(text: "Avant"), drawing, NoteBlock(text: "Après")]
        let engine = makeEngine(blocks)
        #expect(engine.currentBlocks() == blocks)
        #expect(cards(in: engine).count == 1)
    }

    @Test("Insérer un dessin le place après le paragraphe du curseur")
    func insertDrawing() {
        let engine = makeEngine([NoteBlock(text: "Un"), NoteBlock(text: "Deux")])
        engine.textView.selectedRange = NSRange(location: 1, length: 0)
        let drawing = NoteBlock(kind: .drawing, attachmentId: UUID())

        engine.insertAttachment(drawing)

        #expect(engine.currentBlocks() == [NoteBlock(text: "Un"), drawing, NoteBlock(text: "Deux")])
    }

    @Test("Reprendre un dessin met à jour la taille de son papier dans le bloc")
    func reloadDrawingUpdatesSize() throws {
        let id = UUID()
        let engine = makeEngine([NoteBlock(kind: .drawing, attachmentId: id, width: 400, height: 200), NoteBlock(text: "Après")])
        let controller = EditorController()
        controller.attach(engine)

        controller.reloadDrawing(id: id, width: 300, height: 450)
        #expect(engine.currentBlocks().first == NoteBlock(kind: .drawing, attachmentId: id, width: 300, height: 450))
        #expect(try #require(cards(in: engine).first).block.height == 450)

        // Un dessin vidé n'a plus de taille.
        controller.reloadDrawing(id: id, width: nil, height: nil)
        #expect(engine.currentBlocks().first == NoteBlock(kind: .drawing, attachmentId: id))
    }

    @Test("Recharger un dessin repris refait sa carte sans toucher à la note ni à l'historique")
    func reloadDrawing() throws {
        let id = UUID()
        let blocks = [NoteBlock(text: "Avant"), NoteBlock(kind: .drawing, attachmentId: id), NoteBlock(kind: .link, text: "A", url: "https://a.fr")]
        let engine = makeEngine(blocks)
        var changes = 0
        engine.onChange = { changes += 1 }
        let before = try #require(cards(in: engine).first { $0.block.attachmentId == id })
        let otherBefore = try #require(cards(in: engine).first { $0.block.kind == .link })
        let undoCount = engine.textView.undoManager?.canUndo

        engine.reloadAttachments(id: id)

        let after = try #require(cards(in: engine).first { $0.block.attachmentId == id })
        #expect(after !== before)
        #expect(after.block == before.block)
        #expect(try #require(cards(in: engine).first { $0.block.kind == .link }) === otherBefore)
        #expect(engine.currentBlocks().prefix(3).map(\.kind) == [.paragraph, .drawing, .link])
        #expect(changes == 0)
        #expect(engine.textView.undoManager?.canUndo == undoCount)
        // Un identifiant qui n'est pas dans la note ne change rien.
        engine.reloadAttachments(id: UUID())
        #expect(cards(in: engine).count == 2)
    }

    @Test("Le temps d'un son se lit dans son fichier")
    func audioDuration() throws {
        var wav = Data("RIFF".utf8)
        let samples = Data(count: 8_000 * 2)
        func le32(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        func le16(_ value: Int) -> Data { withUnsafeBytes(of: UInt16(value).littleEndian) { Data($0) } }
        wav += le32(36 + samples.count) + Data("WAVEfmt ".utf8) + le32(16) + le16(1) + le16(1) + le32(8_000) + le32(16_000) + le16(2) + le16(16)
        wav += Data("data".utf8) + le32(samples.count) + samples
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).wav")
        try wav.write(to: url)

        let clip = AudioClip(url: url)

        #expect(abs(clip.duration - 1) < 0.05)
        #expect(!clip.isPlaying)
        #expect(AudioClip(url: URL(filePath: "/absent.wav")).duration == 0)
        #expect(CardView.format(75) == "1:15")
    }
}

/// Renommer un enregistrement depuis son menu.
@MainActor
@Suite("Renommer un son")
struct AudioRenameTests {
    private let audioId = UUID()

    @Test("Renommer un son change son nom et garde sa place et son fichier")
    func rename() {
        let engine = BlockEditorEngine()
        engine.load([NoteBlock(text: "Avant"), NoteBlock(kind: .audio, text: "Enregistrement du 6 nov.", attachmentId: audioId)])
        engine.reloadAttachments(id: audioId) { $0.text = "Réunion du lundi" }
        let blocks = engine.currentBlocks()
        #expect(blocks.filter { $0.kind == .audio } == [NoteBlock(kind: .audio, text: "Réunion du lundi", attachmentId: audioId)])
        #expect(blocks.first?.text == "Avant")
    }

    @Test("Le menu d'une carte propose Renommer seulement si l'écran le permet")
    func menuFollowsScreen() {
        let engine = BlockEditorEngine()
        let card = engine.makeCardAttachment(for: NoteBlock(kind: .audio, text: "Son", attachmentId: audioId))
        #expect(card.canRename() == false)
        engine.onRenameAttachment = { _ in }
        #expect(card.canRename() == true)
    }
}
