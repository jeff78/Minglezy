import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Les calculs dans une note (décision D119).
@MainActor
@Suite("Calculs dans l'éditeur")
struct CalcEditorTests {
    private let thousand = "\u{202F}"

    private func engine(_ blocks: [NoteBlock] = [NoteBlock(kind: .paragraph, text: "")]) -> BlockEditorEngine {
        let engine = BlockEditorEngine()
        engine.load(blocks)
        return engine
    }

    /// Simule la saisie, un caractère à la fois, comme le ferait UIKit.
    private func type(_ text: String, in engine: BlockEditorEngine) {
        for character in text {
            let textView = engine.textView
            let range = textView.selectedRange
            let piece = String(character)
            guard engine.textView(textView, shouldChangeTextIn: range, replacementText: piece) else { continue }
            textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: piece, attributes: textView.typingAttributes))
            textView.selectedRange = NSRange(location: range.location + (piece as NSString).length, length: 0)
            engine.textViewDidChange(textView)
        }
    }

    private func replace(_ range: NSRange, with text: String, in engine: BlockEditorEngine) {
        let textView = engine.textView
        guard engine.textView(textView, shouldChangeTextIn: range, replacementText: text) else { return }
        textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: text, attributes: textView.typingAttributes))
        textView.selectedRange = NSRange(location: range.location + (text as NSString).length, length: 0)
        engine.textViewDidChange(textView)
    }

    private func texts(_ engine: BlockEditorEngine) -> [String] {
        engine.currentBlocks().map(\.text)
    }

    @Test("Sans Plus, « = » reste ce qu'on a tapé et l'écran est prévenu, mais les résultats déjà écrits suivent les nombres (D129)")
    func blockedCalculation() {
        let editor = engine()
        type("2 × 3 =", in: editor)
        #expect(texts(editor) == ["2 × 3 = 6"])

        var blocked = 0
        editor.allowsNewCalculations = false
        editor.onCalculationBlocked = { blocked += 1 }
        type("\n10 + 5 =", in: editor)
        #expect(texts(editor) == ["2 × 3 = 6", "10 + 5 ="])
        #expect(blocked == 1)
        // Un texte qui n'est pas un calcul ne prévient pas.
        type("\nRendez-vous =", in: editor)
        #expect(blocked == 1)

        // Le résultat déjà écrit suit le nombre qui change.
        replace(NSRange(location: 0, length: 1), with: "4", in: editor)
        #expect(texts(editor).first == "4 × 3 = 12")

        // Après un abonnement, le calcul de la ligne du curseur s'écrit sans retaper le signe.
        editor.textView.selectedRange = NSRange(location: editor.textView.textStorage.length, length: 0)
        type("\n7 × 6 =", in: editor)
        editor.allowsNewCalculations = true
        editor.completeCalculationAtCaret()
        #expect(texts(editor).last == "7 × 6 = 42")
    }

    @Test("Taper « = » à la fin d'un calcul écrit le résultat, en gardant le curseur à la fin")
    func resultAfterEquals() {
        let editor = engine()
        type("12 × 3 =", in: editor)
        #expect(texts(editor) == ["12 × 3 = 36"])
        #expect(editor.calcResultRuns().map(\.text) == ["36"])
        #expect(editor.textView.selectedRange == NSRange(location: 11, length: 0))
        #expect(editor.currentBlocks().first?.spans == [NoteBlock.Span(location: 9, length: 2, isCalculation: true)])
    }

    @Test("Le résultat a sa couleur, et ce qu'on tape ensuite n'en fait pas partie")
    func colorAndFollowingText() {
        let editor = engine()
        type("2 + 2 =", in: editor)
        let storage = editor.textView.textStorage
        #expect(storage.attribute(.foregroundColor, at: 8, effectiveRange: nil) as? UIColor != UIColor.label)
        #expect(storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor == UIColor.label)

        type(" euros", in: editor)
        #expect(texts(editor) == ["2 + 2 = 4 euros"])
        #expect(editor.calcResultRuns().map(\.text) == ["4"])
    }

    @Test("Changer un nombre met le résultat à jour, sans toucher au curseur")
    func liveUpdate() {
        let editor = engine()
        type("12 × 3 =", in: editor)
        // « 3 » devient « 4 ».
        replace(NSRange(location: 5, length: 1), with: "4", in: editor)
        #expect(texts(editor) == ["12 × 4 = 48"])
        #expect(editor.calcResultRuns().map(\.text) == ["48"])
        #expect(editor.textView.selectedRange.location == 6, "Le curseur reste derrière le nombre tapé")

        // Un résultat plus long déplace ce qui le suit, mais pas le curseur d'avant.
        replace(NSRange(location: 0, length: 2), with: "1 000", in: editor)
        #expect(texts(editor) == ["1 000 × 4 = 4000"])
    }

    @Test("Un résultat enregistré se recharge et se relit à l'identique, sans rien ajouter")
    func roundTrip() {
        let block = NoteBlock(kind: .paragraph, text: "7 × 6 = 42", spans: [NoteBlock.Span(location: 8, length: 2, isCalculation: true)])
        let editor = engine([block])
        #expect(editor.currentBlocks().first == block)
        #expect(editor.calcResultRuns().map(\.text) == ["42"])
    }

    @Test("Un résultat périmé se corrige au chargement")
    func staleOnLoad() {
        let block = NoteBlock(kind: .paragraph, text: "7 × 6 = 40", spans: [NoteBlock.Span(location: 8, length: 2, isCalculation: true)])
        let editor = engine([block])
        editor.recalculate()
        #expect(texts(editor) == ["7 × 6 = 42"])
    }

    @Test("Une ligne « nom = valeur » donne sa valeur aux calculs qui suivent, et les suit quand elle change")
    func variables() {
        let editor = engine()
        type("loyer = 850\nloyer × 12 =", in: editor)
        #expect(texts(editor) == ["loyer = 850", "loyer × 12 = 10\(thousand)200"])

        replace(NSRange(location: 8, length: 3), with: "900", in: editor)
        #expect(texts(editor) == ["loyer = 900", "loyer × 12 = 10\(thousand)800"])
    }

    @Test("Un nom défini plus bas ne compte pas pour une ligne plus haut")
    func variablesFlowDownOnly() {
        let editor = engine([NoteBlock(text: "prix × 2 ="), NoteBlock(text: "prix = 5")])
        editor.textView.selectedRange = NSRange(location: 10, length: 0)
        type(" ", in: editor)
        editor.textView.selectedRange = NSRange(location: 10, length: 0)
        editor.pendingCalcTrigger = "="
        editor.insertCalcResult(afterTyping: "=")
        #expect(texts(editor).first == "prix × 2 = ", "Pas de résultat : prix n'est défini qu'après")
    }

    @Test("Une ligne qui n'est pas un calcul ne reçoit rien")
    func notACalculation() {
        let editor = engine()
        type("Rendez-vous demain =", in: editor)
        #expect(texts(editor) == ["Rendez-vous demain ="])
        #expect(editor.calcResultRuns().isEmpty)

        let divide = engine()
        type("1 / 0 =", in: divide)
        #expect(texts(divide) == ["1 / 0 ="])
    }

    @Test("« = » au milieu d'une ligne ne calcule pas")
    func equalsInTheMiddle() {
        let editor = engine([NoteBlock(text: "2 + 2 ")])
        editor.textView.selectedRange = NSRange(location: 2, length: 0)
        type("=", in: editor)
        #expect(texts(editor) == ["2 =+ 2 "])
        #expect(editor.calcResultRuns().isEmpty)
    }

    @Test("Une équation à une inconnue suivie de « ? » écrit sa solution après une flèche")
    func equation() {
        let editor = engine()
        type("2x + 3 = 11 ?", in: editor)
        #expect(texts(editor) == ["2x + 3 = 11 → x = 4"])
        #expect(editor.calcResultRuns().map(\.text) == ["x = 4"])

        // Elle suit l'équation quand on la change.
        replace(NSRange(location: 9, length: 2), with: "21", in: editor)
        #expect(texts(editor) == ["2x + 3 = 21 → x = 9"])

        let quadratic = engine()
        type("x² - 4 = 0?", in: quadratic)
        #expect(texts(quadratic) == ["x² - 4 = 0 → x = -2 ou x = 2"])
    }

    @Test("Un « ? » ordinaire reste un « ? »")
    func plainQuestionMark() {
        let editor = engine()
        type("Tu viens ?", in: editor)
        #expect(texts(editor) == ["Tu viens ?"])
        let noSolution = engine()
        type("x² + 1 = 0 ?", in: noSolution)
        #expect(texts(noSolution) == ["x² + 1 = 0 ?"])
    }

    @Test("Les listes et les titres calculent, pas les blocs de texte ni les notes en lecture seule")
    func whereItWorks() {
        let list = engine([NoteBlock(kind: .bullet, text: "")])
        list.textView.selectedRange = NSRange(location: 1, length: 0)
        type("5 × 5 =", in: list)
        #expect(texts(list) == ["5 × 5 = 25"])
        #expect(list.currentBlocks().first?.kind == .bullet)

        let code = engine([NoteBlock(kind: .monospaced, text: "5 × 5 ")])
        code.textView.selectedRange = NSRange(location: 6, length: 0)
        type("=", in: code)
        #expect(texts(code) == ["5 × 5 ="])
        #expect(code.currentBlocks().first?.kind == .monospaced)

        let readOnly = engine([NoteBlock(text: "5 × 5 ")])
        readOnly.isReadOnly = true
        readOnly.textView.selectedRange = NSRange(location: 6, length: 0)
        type("=", in: readOnly)
        #expect(readOnly.calcResultRuns().isEmpty)
    }

    @Test("Une longue note sans calcul n'est pas ralentie, avec beaucoup de calculs elle reste rapide")
    func performance() {
        let plain = engine((0..<3_000).map { NoteBlock(text: "Ligne \($0) sans calcul") })
        let start = Date()
        type("a", in: plain)
        #expect(Date().timeIntervalSince(start) < 1.5)

        var blocks = (0..<300).map { NoteBlock(text: "v\($0) = \($0)") }
        blocks.append(NoteBlock(text: "v299 × 2 ="))
        let many = engine(blocks)
        many.textView.selectedRange = NSRange(location: (many.textView.textStorage.string as NSString).length, length: 0)
        let begin = Date()
        type(" ", in: many)
        many.textView.selectedRange = NSRange(location: (many.textView.textStorage.string as NSString).length - 1, length: 0)
        #expect(Date().timeIntervalSince(begin) < 3)
    }
}
