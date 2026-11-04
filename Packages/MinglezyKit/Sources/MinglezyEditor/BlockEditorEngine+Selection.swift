import MinglezyCore
import UIKit

extension BlockEditorEngine {
    /// Le texte de la case à cocher non cochée où se trouve le curseur, ou `nil` s'il n'y en a pas
    /// ou si la case est vide. Sert à transformer une ligne en tâche.
    public func openCheckboxTextAtCaret() -> String? {
        let storage = textView.textStorage
        guard storage.length > 0 else { return nil }
        let nsString = storage.string as NSString
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        guard paragraph.length > 0 else { return nil }

        let info = blockInfo(of: paragraph)
        guard info.kind == .checkbox, !info.checked else { return nil }

        let endsWithNewline = nsString.character(at: NSMaxRange(paragraph) - 1) == 10
        let content = NSRange(location: paragraph.location, length: paragraph.length - (endsWithNewline ? 1 : 0))
        let text = makeBlocks(forParagraph: content).first?.text.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return text.isEmpty ? nil : text
    }

    /// Prévient l'écran quand le curseur entre dans une case à cocher ouverte, ou en sort.
    func reportCaretContext() {
        guard let onCaretOnOpenCheckboxChange else { return }
        onCaretOnOpenCheckboxChange(openCheckboxTextAtCaret() != nil)
    }
}
