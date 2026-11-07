import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Les liens d'une note vers une autre (décision D119).
@MainActor
@Suite("Liens entre notes dans l'éditeur")
struct NoteLinkEditorTests {
    private let target = UUID()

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

    private func linkSpans(_ engine: BlockEditorEngine) -> [NoteBlock.Span] {
        engine.currentBlocks().flatMap(\.spans).filter { $0.noteLink != nil }
    }

    private func linkBlock(title: String = "Courses") -> NoteBlock {
        NoteBlock(
            kind: .paragraph, text: "Voir \(title) demain",
            spans: [NoteBlock.Span(location: 5, length: (title as NSString).length, noteLink: target.uuidString)]
        )
    }

    @Test("Un lien enregistré se recharge et se relit à l'identique")
    func roundTrip() {
        let block = linkBlock()
        let editor = engine([block])
        #expect(editor.currentBlocks().first?.spans == block.spans)
        #expect(editor.currentBlocks().first?.text == block.text)
        #expect(editor.noteLinkIds() == [target])
    }

    @Test("Le lien est bleu et souligné, gris quand la note est introuvable")
    func appearance() {
        let editor = engine([linkBlock()])
        let storage = editor.textView.textStorage
        #expect(storage.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? UIColor == .tintColor)
        #expect(storage.attribute(.underlineStyle, at: 6, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(storage.attribute(.underlineStyle, at: 0, effectiveRange: nil) == nil)

        editor.setNoteLinkStates([target: .missing])
        #expect(storage.attribute(.foregroundColor, at: 6, effectiveRange: nil) as? UIColor == .secondaryLabel)
        #expect(editor.currentBlocks().first?.text == "Voir Courses demain", "Un lien introuvable garde son texte")
        #expect(linkSpans(editor).count == 1)
    }

    @Test("« >> » insère un lien à la place des chevrons, et ce qu'on tape après n'en fait pas partie")
    func insertAndKeepTyping() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Voir ")])
        editor.textView.selectedRange = NSRange(location: 5, length: 0)
        type(">", in: editor)
        type(">", in: editor)
        editor.insertNoteLink(id: target, title: "Courses")
        #expect(editor.currentBlocks().first?.text == "Voir Courses ")
        #expect(linkSpans(editor) == [NoteBlock.Span(location: 5, length: 7, noteLink: target.uuidString)])

        type("demain", in: editor)
        #expect(editor.currentBlocks().first?.text == "Voir Courses demain")
        #expect(linkSpans(editor) == [NoteBlock.Span(location: 5, length: 7, noteLink: target.uuidString)])
    }

    @Test("Sans chevrons devant le curseur, le lien s'insère au curseur")
    func insertWithoutChevrons() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Voir ")])
        editor.textView.selectedRange = NSRange(location: 5, length: 0)
        editor.insertNoteLink(id: target, title: "Courses")
        #expect(editor.currentBlocks().first?.text == "Voir Courses ")
        #expect(linkSpans(editor).count == 1)
    }

    @Test("Taper juste après le lien, sans espace, n'étend pas le lien")
    func typingRightAfter() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Courses", spans: [NoteBlock.Span(location: 0, length: 7, noteLink: target.uuidString)])])
        editor.textView.selectedRange = NSRange(location: 7, length: 0)
        type("!", in: editor)
        #expect(linkSpans(editor) == [NoteBlock.Span(location: 0, length: 7, noteLink: target.uuidString)])
    }

    @Test("Modifier le texte d'un lien en fait un simple texte")
    func editingRemovesTheLink() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Courses", spans: [NoteBlock.Span(location: 0, length: 7, noteLink: target.uuidString)])])
        editor.textView.selectedRange = NSRange(location: 3, length: 0)
        type("x", in: editor)
        #expect(linkSpans(editor).isEmpty)
        #expect(editor.currentBlocks().first?.text == "Couxrses")
    }

    @Test("Le lien suit le titre de la note visée, sans que la saisie ne soit touchée")
    func followsTheTitle() {
        let editor = engine([linkBlock(title: "Courses")])
        editor.textView.selectedRange = NSRange(location: 19, length: 0)  // à la fin
        editor.setNoteLinkStates([target: .available(title: "Courses de la semaine")])
        #expect(editor.currentBlocks().first?.text == "Voir Courses de la semaine demain")
        #expect(linkSpans(editor) == [NoteBlock.Span(location: 5, length: 21, noteLink: target.uuidString)])
        // Le curseur, après le lien, reste à la même place dans le texte qui suit.
        #expect(editor.textView.selectedRange.location == 19 + 14)

        // Un titre plus court, puis rien de nouveau si le titre n'a pas changé.
        editor.setNoteLinkStates([target: .available(title: "Liste")])
        #expect(editor.currentBlocks().first?.text == "Voir Liste demain")
        editor.setNoteLinkStates([target: .available(title: "Liste")])
        #expect(editor.currentBlocks().first?.text == "Voir Liste demain")
    }

    @Test("Un lien vers une note verrouillée ne montre pas son titre")
    func lockedTitleIsHidden() {
        let editor = engine([linkBlock(title: "Secret")])
        editor.setNoteLinkStates([target: .locked])
        let text = editor.currentBlocks().first?.text ?? ""
        #expect(!text.contains("Secret"))
        #expect(text.contains("Note verrouillée"))
        #expect(linkSpans(editor).count == 1)
    }

    @Test("Un lien dont le texte a été modifié ne suit plus le titre")
    func editedLinkDoesNotFollow() {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Courses", spans: [NoteBlock.Span(location: 0, length: 7, noteLink: target.uuidString)])])
        editor.textView.selectedRange = NSRange(location: 3, length: 0)
        type("x", in: editor)
        editor.setNoteLinkStates([target: .available(title: "Autre titre")])
        #expect(editor.currentBlocks().first?.text == "Couxrses")
    }

    @Test("« >> » au début d'un mot propose les notes, au milieu d'un mot non, ni en lecture seule")
    func trigger() async {
        let editor = engine([NoteBlock(kind: .paragraph, text: "Voir ")])
        var requests = 0
        editor.onRequestNoteLink = { requests += 1 }

        editor.textView.selectedRange = NSRange(location: 5, length: 0)
        type(">", in: editor)
        type(">", in: editor)
        await Task.yield()
        #expect(requests == 1)

        // Au milieu d'un mot : « a>> ».
        let inWord = engine([NoteBlock(kind: .paragraph, text: "ab")])
        inWord.onRequestNoteLink = { requests += 1 }
        inWord.textView.selectedRange = NSRange(location: 2, length: 0)
        type(">", in: inWord)
        type(">", in: inWord)
        await Task.yield()
        #expect(requests == 1)

        let readOnly = engine([NoteBlock(kind: .paragraph, text: "Voir ")])
        readOnly.isReadOnly = true
        readOnly.onRequestNoteLink = { requests += 1 }
        readOnly.textView.selectedRange = NSRange(location: 5, length: 0)
        type(">", in: readOnly)
        type(">", in: readOnly)
        await Task.yield()
        #expect(requests == 1)
    }

    @Test("Les liens vers une note sont listés une fois chacun")
    func uniqueIds() {
        let other = UUID()
        let block = NoteBlock(
            kind: .paragraph, text: "A B A",
            spans: [
                NoteBlock.Span(location: 0, length: 1, noteLink: target.uuidString),
                NoteBlock.Span(location: 2, length: 1, noteLink: other.uuidString),
                NoteBlock.Span(location: 4, length: 1, noteLink: target.uuidString),
            ]
        )
        #expect(engine([block]).noteLinkIds() == [target, other])
    }
}
