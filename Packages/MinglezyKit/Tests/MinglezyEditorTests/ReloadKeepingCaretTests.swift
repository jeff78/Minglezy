import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Ce que les autres écrivent arrive dans la note ouverte sans déplacer le curseur (décision D113, jalon 3).
@MainActor
@Suite("Recharger l'éditeur sans bouger le curseur")
struct ReloadKeepingCaretTests {
    private func blocks(_ texts: [String]) -> [NoteBlock] { texts.map { NoteBlock(kind: .paragraph, text: $0) } }

    private func engine(_ texts: [String]) -> BlockEditorEngine {
        let engine = BlockEditorEngine()
        engine.load(blocks(texts))
        return engine
    }

    private func caret(_ engine: BlockEditorEngine) -> (paragraph: Int, offset: Int) {
        let string = engine.textView.textStorage.string as NSString
        let paragraphs = string.components(separatedBy: "\n")
        var start = 0
        for (index, paragraph) in paragraphs.enumerated() {
            let length = (paragraph as NSString).length
            if engine.textView.selectedRange.location <= start + length { return (index, engine.textView.selectedRange.location - start) }
            start += length + 1
        }
        return (paragraphs.count - 1, 0)
    }

    @Test("Un paragraphe ajouté avant le curseur ne le déplace pas hors de son paragraphe")
    func paragraphInsertedBeforeTheCaret() {
        let editor = engine(["Titre", "Pain", "Lait entier", "Oeufs"])
        editor.textView.selectedRange = NSRange(location: ("Titre\nPain\n" as NSString).length + 4, length: 0)  // « Lait| entier »
        #expect(caret(editor).paragraph == 2 && caret(editor).offset == 4)

        editor.reloadKeepingCaret(blocks(["Titre", "Beurre", "Pain", "Lait entier", "Oeufs"]))
        #expect(caret(editor).paragraph == 3, "Le curseur suit son paragraphe")
        #expect(caret(editor).offset == 4, "Au même endroit dans le paragraphe")
        #expect(editor.currentBlocks().map(\.text) == ["Titre", "Beurre", "Pain", "Lait entier", "Oeufs"])
    }

    @Test("Un paragraphe modifié par un autre garde le curseur à la même place")
    func paragraphChangedByAnotherPerson() {
        let editor = engine(["Pain", "Lait"])
        editor.textView.selectedRange = NSRange(location: 2, length: 0)
        editor.reloadKeepingCaret(blocks(["Pain complet", "Lait"]))
        #expect(caret(editor).paragraph == 0 && caret(editor).offset == 2)
    }

    @Test("Un paragraphe supprimé laisse le curseur dans la note, sans sortir du texte")
    func caretStaysInsideAfterDeletion() {
        let editor = engine(["Un", "Deux", "Trois"])
        editor.textView.selectedRange = NSRange(location: ("Un\nDeux\n" as NSString).length + 3, length: 0)
        editor.reloadKeepingCaret(blocks(["Un"]))
        #expect(editor.textView.selectedRange.location <= editor.textView.textStorage.length)
        #expect(editor.currentBlocks().map(\.text) == ["Un"])
    }

    @Test("Un texte en cours de composition n'est pas remplacé")
    func composingTextIsLeftAlone() {
        let editor = engine(["Bonjour"])
        editor.reloadKeepingCaret(blocks(["Bonjour", "Salut"]))
        #expect(editor.currentBlocks().count == 2)
    }

    private func highlighted(_ editor: BlockEditorEngine) -> [String] {
        let storage = editor.textView.textStorage
        var result: [String] = []
        (storage.string as NSString).enumerateSubstrings(in: NSRange(location: 0, length: storage.length), options: .byParagraphs) { text, range, _, _ in
            if let text, storage.attribute(.backgroundColor, at: range.location, effectiveRange: nil) != nil { result.append(text) }
        }
        return result
    }

    @Test("Les paragraphes modifiés par d'autres sont surlignés, sans changer la note, et le surlignage suit un rechargement")
    func highlightsAreOnlyDisplay() {
        let editor = engine(["Titre", "Pain", "Lait"])
        let before = editor.currentBlocks()
        editor.highlightTexts = ["Lait"]
        editor.applyHighlights()
        #expect(highlighted(editor) == ["Lait"])
        #expect(editor.currentBlocks() == before, "Le surlignage n'est pas enregistré dans la note")

        editor.reloadKeepingCaret(blocks(["Titre", "Beurre", "Pain", "Lait"]))
        #expect(highlighted(editor) == ["Lait"], "Il suit le paragraphe après un rechargement")

        editor.highlightTexts = []
        editor.applyHighlights()
        #expect(highlighted(editor).isEmpty)
    }
}
