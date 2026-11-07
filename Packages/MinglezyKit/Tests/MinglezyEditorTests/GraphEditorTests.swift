import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Les graphiques dans l'éditeur (décision D119).
@MainActor
@Suite("Graphiques dans l'éditeur")
struct GraphEditorTests {
    private let graphId = UUID()

    private func engine(_ blocks: [NoteBlock]) -> BlockEditorEngine {
        let engine = BlockEditorEngine()
        engine.load(blocks)
        return engine
    }

    private func graphs(in engine: BlockEditorEngine) -> [CardAttachment] {
        var found: [CardAttachment] = []
        let storage = engine.textView.textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
            if let card = value as? CardAttachment, card.block.kind == .graph { found.append(card) }
        }
        return found
    }

    @Test("Un graphique se recharge et se relit à l'identique, dans son paragraphe")
    func roundTrip() {
        let block = NoteBlock(kind: .graph, text: "y = 2x + 1", attachmentId: graphId)
        let editor = engine([NoteBlock(text: "Avant"), block, NoteBlock(text: "Après")])
        #expect(graphs(in: editor).count == 1)
        #expect(editor.currentBlocks().filter { $0.kind == .graph } == [block])
        #expect(editor.currentBlocks().map(\.text).contains("Avant") && editor.currentBlocks().map(\.text).contains("Après"))
    }

    @Test("Changer la fonction d'un graphique garde sa place et son identifiant")
    func changeFunction() {
        let editor = engine([NoteBlock(text: "Avant"), NoteBlock(kind: .graph, text: "y = x", attachmentId: graphId)])
        editor.reloadAttachments(id: graphId) { $0.text = "y = x²" }
        let blocks = editor.currentBlocks()
        #expect(blocks.filter { $0.kind == .graph } == [NoteBlock(kind: .graph, text: "y = x²", attachmentId: graphId)])
        #expect(blocks.first?.text == "Avant")
    }

    @Test("Un graphique s'insère comme une autre pièce jointe, à la suite du paragraphe courant")
    func insert() {
        let editor = engine([NoteBlock(text: "Voici")])
        editor.textView.selectedRange = NSRange(location: 5, length: 0)
        editor.insertAttachment(NoteBlock(kind: .graph, text: "f(x) = x²", attachmentId: graphId))
        let kinds = editor.currentBlocks().map(\.kind)
        #expect(kinds.first == .paragraph)
        #expect(kinds.contains(.graph))
    }

    @Test("La carte d'un graphique est large, comme une vidéo ou un dessin")
    func cardHeight() {
        #expect(CardMetrics.isWide(.graph))
        #expect(CardMetrics.previewHeight(kind: .graph, width: 300) == 180)
        #expect(CardMetrics.previewHeight(kind: .graph, width: 1000) == 260)
    }
}
