import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Mentionner une personne d'une note partagée (décision D113, jalon 5).
@MainActor
@Suite("Mentions dans l'éditeur")
struct MentionTests {
    private func engine(_ blocks: [NoteBlock]) -> BlockEditorEngine {
        let engine = BlockEditorEngine()
        engine.load(blocks)
        return engine
    }

    /// Simule la saisie comme le ferait UIKit.
    private func type(_ text: String, in engine: BlockEditorEngine) {
        let textView = engine.textView
        let range = textView.selectedRange
        guard engine.textView(textView, shouldChangeTextIn: range, replacementText: text) else { return }
        textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: text, attributes: textView.typingAttributes))
        textView.selectedRange = NSRange(location: range.location + (text as NSString).length, length: 0)
        engine.textViewDidChange(textView)
    }

    private func mentionSpans(_ engine: BlockEditorEngine) -> [NoteBlock.Span] {
        engine.currentBlocks().flatMap(\.spans).filter { $0.mention != nil }
    }

    @Test("Une mention enregistrée se recharge et se relit à l'identique")
    func roundTrip() {
        let block = NoteBlock(
            kind: .paragraph, text: "Salut @Camille, tu viens ?",
            spans: [NoteBlock.Span(location: 6, length: 8, mention: "camille")])
        let editor = engine([block])
        #expect(editor.currentBlocks().first?.spans == block.spans)
        #expect(editor.currentBlocks().first?.text == block.text)
    }

    @Test("Insérer une mention remplace le « @ » tapé, et ce qu'on tape après n'en fait pas partie")
    func insertAndKeepTyping() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Salut ")])
        editor.textView.selectedRange = NSRange(location: 6, length: 0)
        editor.canMention = true
        type("@", in: editor)
        editor.insertMention(id: "camille", name: "Camille")
        #expect(editor.currentBlocks().first?.text == "Salut @Camille ")
        #expect(mentionSpans(editor) == [NoteBlock.Span(location: 6, length: 8, mention: "camille")])

        type("merci", in: editor)
        #expect(editor.currentBlocks().first?.text == "Salut @Camille merci")
        #expect(mentionSpans(editor) == [NoteBlock.Span(location: 6, length: 8, mention: "camille")], "Le texte tapé après reste à part")
    }

    @Test("Taper juste après le nom, sans espace, n'étend pas la mention")
    func typingRightAfterTheName() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "@Camille", spans: [NoteBlock.Span(location: 0, length: 8, mention: "camille")])])
        editor.textView.selectedRange = NSRange(location: 8, length: 0)
        type("!", in: editor)
        #expect(mentionSpans(editor) == [NoteBlock.Span(location: 0, length: 8, mention: "camille")])
    }

    @Test("Modifier le nom d'une mention en fait un simple texte")
    func editingTheNameRemovesTheMention() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "@Camille", spans: [NoteBlock.Span(location: 0, length: 8, mention: "camille")])])
        editor.textView.selectedRange = NSRange(location: 4, length: 0)
        type("x", in: editor)
        #expect(mentionSpans(editor).isEmpty)
        #expect(editor.currentBlocks().first?.text == "@Camxille")
    }

    @Test("Effacer un bout du nom en fait un simple texte")
    func deletingPartOfTheName() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "@Camille", spans: [NoteBlock.Span(location: 0, length: 8, mention: "camille")])])
        let textView = editor.textView
        let range = NSRange(location: 7, length: 1)
        if editor.textView(textView, shouldChangeTextIn: range, replacementText: "") {
            textView.textStorage.replaceCharacters(in: range, with: "")
            editor.textViewDidChange(textView)
        }
        #expect(mentionSpans(editor).isEmpty)
    }

    @Test("« @ » au début d'un mot propose les personnes, au milieu d'un mot non, ni sans personne à mentionner")
    func trigger() async {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Salut ")])
        var requests = 0
        editor.onRequestMention = { requests += 1 }

        editor.canMention = false
        editor.textView.selectedRange = NSRange(location: 6, length: 0)
        type("@", in: editor)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(requests == 0, "Pas de personne à mentionner")

        editor.canMention = true
        editor.textView.selectedRange = NSRange(location: 7, length: 0)
        type("a", in: editor)
        type("@", in: editor)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(requests == 0, "Au milieu d'un mot")

        editor.textView.selectedRange = NSRange(location: 0, length: 0)
        type("@", in: editor)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(requests == 1, "Au début d'un mot")
    }

    @Test("En lecture seule, on ne mentionne personne")
    func readOnly() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Texte")])
        editor.isReadOnly = true
        editor.insertMention(id: "camille", name: "Camille")
        #expect(editor.currentBlocks().first?.text == "Texte")
    }
}
