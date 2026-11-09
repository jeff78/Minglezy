import MinglezyCore
import UIKit

/// Les calculs dans une note (décision D119) : `12 × 3 =` écrit son résultat, qui suit les nombres quand ils changent.
///
/// Le résultat est du texte ordinaire dans la note (`12 × 3 = 36`), marqué par l'attribut `inlineCalc` pour qu'on sache le recalculer.
/// Une ligne `loyer = 850` donne une valeur au nom `loyer`, utilisable dans les lignes qui suivent. Une équation à une inconnue suivie
/// de « ? » (`2x + 3 = 11 ?`) écrit sa solution après « → ».
extension BlockEditorEngine {
    /// Les résultats de calcul prennent une couleur à part.
    func applyCalcResults(in content: NSRange) {
        guard content.length > 0 else { return }
        let storage = textView.textStorage
        storage.enumerateAttribute(.inlineCalc, in: content) { value, run, _ in
            guard value != nil else { return }
            storage.addAttribute(.foregroundColor, value: BlockStyle.uiColor(for: .green), range: run)
        }
    }

    /// Un paragraphe de texte courant, avec ce qu'il faut pour lire son calcul.
    private struct CalcLine {
        var content: NSRange
        var run: NSRange?
    }

    /// Les paragraphes où l'on peut calculer : ni image, tableau, pièce jointe, ni bloc de texte (du code).
    private func calcLines() -> [CalcLine] {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        var lines: [CalcLine] = []
        var location = 0
        while location < nsString.length {
            let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(paragraph)
            let info = blockInfo(of: paragraph)
            guard !info.kind.isAtomic, info.kind != .monospaced else { continue }
            let terminator = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10 ? 1 : 0
            let marker = info.kind.hasMarker ? 1 : 0
            let content = NSRange(location: paragraph.location + marker, length: max(0, paragraph.length - marker - terminator))
            guard content.length > 0 else { continue }
            var run: NSRange?
            storage.enumerateAttribute(.inlineCalc, in: content) { value, range, stop in
                if value != nil {
                    run = range
                    stop.pointee = true
                }
            }
            lines.append(CalcLine(content: content, run: run))
        }
        return lines
    }

    private func text(in range: NSRange) -> String {
        (textView.textStorage.string as NSString).substring(with: range).replacingOccurrences(of: "\u{FFFC}", with: "")
    }

    /// Passe sur toute la note de haut en bas : les noms définis par les lignes `nom = valeur`, et ce que chaque résultat devrait valoir.
    /// S'arrête avant `limit` (une position dans le texte) quand on en donne une.
    private func calcPass(before limit: Int? = nil) -> (variables: [String: Decimal], changes: [(range: NSRange, text: String)]) {
        var variables: [String: Decimal] = [:]
        var changes: [(range: NSRange, text: String)] = []
        for line in calcLines() {
            if let limit, line.content.location >= limit { break }
            if let run = line.run {
                let prefix = text(in: NSRange(location: line.content.location, length: run.location - line.content.location))
                if let result = NoteMath.result(after: prefix, variables: variables), result != text(in: run) {
                    changes.append((run, result))
                }
            } else if let definition = NoteMath.definition(in: text(in: line.content), variables: variables) {
                variables[definition.name] = definition.value
            }
        }
        return (variables, changes)
    }

    /// Remet à jour tous les résultats. Sans effet quand le texte n'a ni « = », ni résultat : une note ordinaire ne coûte rien.
    func recalculate() {
        let storage = textView.textStorage
        guard textView.markedTextRange == nil, storage.length < 200_000, (storage.string as NSString).contains("=") else { return }
        let pass = calcPass()
        guard !pass.changes.isEmpty else { return }
        replaceCalcResults(pass.changes)
    }

    /// Remplace le texte de ces résultats, de bas en haut pour que les positions restent justes, sans que ce soit une frappe.
    private func replaceCalcResults(_ changes: [(range: NSRange, text: String)]) {
        let storage = textView.textStorage
        var selection = textView.selectedRange
        withApplying {
            for change in changes.sorted(by: { $0.range.location > $1.range.location }) {
                guard NSMaxRange(change.range) <= storage.length else { continue }
                let attributes = storage.attributes(at: change.range.location, effectiveRange: nil)
                storage.replaceCharacters(in: change.range, with: NSAttributedString(string: change.text, attributes: attributes))
                let newLength = (change.text as NSString).length
                if selection.location >= NSMaxRange(change.range) {
                    selection.location += newLength - change.range.length
                } else if selection.location > change.range.location {
                    selection.location = change.range.location + newLength
                }
            }
            textView.selectedRange = NSRange(location: min(selection.location, storage.length), length: 0)
        }
    }

    /// « = » ou « ? » vient d'être tapé à la fin d'une ligne : écrit le résultat si la ligne est un calcul, ou une équation qu'on sait
    /// résoudre. Sinon le caractère reste ce qu'on a tapé.
    func insertCalcResult(afterTyping trigger: String) {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let caret = textView.selectedRange.location
        guard textView.selectedRange.length == 0, caret >= 1, caret <= nsString.length else { return }
        let paragraph = nsString.paragraphRange(for: NSRange(location: caret - 1, length: 0))
        let info = blockInfo(of: paragraph)
        guard !info.kind.isAtomic, info.kind != .monospaced else { return }
        let marker = info.kind.hasMarker ? 1 : 0
        let lineStart = paragraph.location + marker
        guard caret > lineStart else { return }
        let line = text(in: NSRange(location: lineStart, length: caret - lineStart))
        // Les noms définis plus haut, pas ceux d'une ligne plus bas.
        let variables = calcPass(before: paragraph.location).variables

        let replaced: NSRange
        let joiner: String
        let result: String?
        if trigger == "=" {
            result = NoteMath.result(after: line, variables: variables)
            replaced = NSRange(location: caret, length: 0)
            joiner = " "
        } else {
            let equation = String(line.dropLast()).trimmingCharacters(in: .whitespaces)
            result = NoteMath.result(after: equation + " →", variables: variables)
            // Le « ? » et les espaces qui le précèdent laissent la place à « → ».
            var start = caret - 1
            while start > lineStart, nsString.character(at: start - 1) == 32 { start -= 1 }
            replaced = NSRange(location: start, length: caret - start)
            joiner = " → "
        }
        guard let result else { return }
        // Sans Minglezy Plus, le « = » reste ce qu'on a tapé et l'écran le dit (D129).
        guard allowsNewCalculations else {
            onCalculationBlocked?()
            return
        }

        recordUndoPoint()
        var base = textView.typingAttributes
        base[.inlineCalc] = nil
        base[.inlineMention] = ""
        base[.inlineNoteLink] = ""
        var resultAttributes = base
        resultAttributes[.inlineCalc] = "1"
        let inserted = NSMutableAttributedString(string: joiner, attributes: base)
        inserted.append(NSAttributedString(string: result, attributes: resultAttributes))
        withApplying {
            storage.replaceCharacters(in: replaced, with: inserted)
            textView.selectedRange = NSRange(location: replaced.location + inserted.length, length: 0)
        }
        normalize(in: NSRange(location: replaced.location, length: inserted.length))
        updateUndoItems()
    }

    /// Écrit le résultat de la ligne du curseur quand elle finit par « = » ou « ? », comme si on venait de le taper. Sert après un
    /// abonnement : le calcul refusé s'écrit sans retaper le signe.
    func completeCalculationAtCaret() {
        let nsString = textView.textStorage.string as NSString
        let caret = textView.selectedRange.location
        guard textView.selectedRange.length == 0, caret >= 1, caret <= nsString.length else { return }
        let last = nsString.substring(with: NSRange(location: caret - 1, length: 1))
        guard last == "=" || last == "?" else { return }
        insertCalcResult(afterTyping: last)
        onChange?()
    }

    /// Les résultats de calcul du texte, pour les tests : la plage et le texte de chacun.
    func calcResultRuns() -> [(range: NSRange, text: String)] {
        var runs: [(NSRange, String)] = []
        let storage = textView.textStorage
        storage.enumerateAttribute(.inlineCalc, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            if value != nil { runs.append((range, (storage.string as NSString).substring(with: range))) }
        }
        return runs
    }
}
