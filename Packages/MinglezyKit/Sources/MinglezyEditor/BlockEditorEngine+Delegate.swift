import MinglezyCore
import UIKit

// MARK: - Saisie

extension BlockEditorEngine: UITextViewDelegate {
    public func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard !isApplying else { return true }
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let start = min(range.location, nsString.length)
        let safe = NSRange(location: start, length: min(range.length, nsString.length - start))

        if textView.markedTextRange == nil {
            if text == "\n", handleReturn(in: safe) { return false }
            if text.isEmpty, safe.length == 1, handleDeleteAfterImage(in: safe) { return false }
            if !text.isEmpty, text != "\n", safe.length == 0, isInImageParagraph(at: safe.location) { return false }
        }

        let edit = NSRange(location: safe.location, length: (text as NSString).length)
        if pendingEdit == nil { pendingEdit = edit } else { pendingFull = true }
        return true
    }

    public func textViewDidChange(_ textView: UITextView) {
        guard !isApplying else { return }
        if textView.markedTextRange == nil {
            let dirty = pendingFull ? nil : pendingEdit
            pendingEdit = nil
            pendingFull = false
            normalize(in: dirty)
        }
        onEmptyChange?(textView.textStorage.length == 0)
        reportCaretContext()
        onChange?()
    }

    public func textViewDidChangeSelection(_ textView: UITextView) {
        guard !isApplying else { return }
        let selection = textView.selectedRange
        reportCaretContext()
        defer { previousSelectionLocation = textView.selectedRange.location }
        guard selection.length == 0 else { return }
        keepCaretAfterMarker(movingBackward: previousSelectionLocation == selection.location + 1)
    }

    /// Le curseur ne reste jamais devant une puce ou une case, il se place juste après.
    /// Quand il vient de la droite, il passe à la fin du paragraphe précédent.
    func keepCaretAfterMarker(movingBackward: Bool = false) {
        let storage = textView.textStorage
        let selection = textView.selectedRange
        guard selection.length == 0, selection.location < storage.length else { return }
        let nsString = storage.string as NSString
        let atParagraphStart = selection.location == 0 || nsString.character(at: selection.location - 1) == 10
        guard atParagraphStart,
            storage.attribute(.attachment, at: selection.location, effectiveRange: nil) is MarkerAttachment
        else { return }
        let target = movingBackward && selection.location > 0 ? selection.location - 1 : selection.location + 1
        textView.selectedRange = NSRange(location: target, length: 0)
    }

    // MARK: Règles de saisie des blocs

    /// Touche Entrée dans une liste ou un intertitre. Renvoie `true` si le moteur a géré la saisie.
    func handleReturn(in range: NSRange) -> Bool {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let paragraph = nsString.paragraphRange(for: NSRange(location: range.location, length: 0))
        let info = blockInfo(of: paragraph)

        switch info.kind {
        case .bullet, .checkbox:
            let terminator = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10 ? 1 : 0
            let contentLength = paragraph.length - 1 - terminator
            if contentLength == 0, range.length == 0 {
                // Entrée sur un élément vide : on sort de la liste.
                storage.replaceCharacters(in: NSRange(location: paragraph.location, length: 1), with: "")
                textView.selectedRange = NSRange(location: paragraph.location, length: 0)
                finishStructuralEdit(around: paragraph.location)
                return true
            }
            let target = NSRange(location: max(range.location, paragraph.location + 1), length: range.length)
            let insertion = NSMutableAttributedString(string: "\n", attributes: BlockStyle.attributes(for: info.kind))
            insertion.append(markerString(kind: info.kind, checked: false))
            storage.replaceCharacters(in: target, with: insertion)
            textView.selectedRange = NSRange(location: target.location + insertion.length, length: 0)
            finishStructuralEdit(around: target.location)
            return true

        case .heading:
            let atStart = range.location == paragraph.location && paragraph.length > 1
            let newline = NSAttributedString(string: "\n", attributes: BlockStyle.attributes(for: atStart ? .paragraph : .heading))
            storage.replaceCharacters(in: range, with: newline)
            let next = range.location + 1
            if !atStart, next < storage.length {
                // Le texte après le curseur devient un paragraphe normal.
                let tail = (storage.string as NSString).paragraphRange(for: NSRange(location: next, length: 0))
                storage.addAttribute(.blockKind, value: NoteBlock.Kind.paragraph.rawValue, range: tail)
            }
            textView.selectedRange = NSRange(location: next, length: 0)
            finishStructuralEdit(around: range.location)
            textView.typingAttributes = BlockStyle.attributes(for: atStart ? .heading : .paragraph)
            return true

        case .paragraph, .image:
            return false
        }
    }

    /// Retour arrière au début du paragraphe qui suit une image : l'image est supprimée.
    func handleDeleteAfterImage(in range: NSRange) -> Bool {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        guard range.location > 0, range.location < nsString.length, nsString.character(at: range.location) == 10,
            storage.attribute(.attachment, at: range.location - 1, effectiveRange: nil) is ImageAttachment
        else { return false }
        storage.replaceCharacters(in: NSRange(location: range.location - 1, length: 2), with: "")
        textView.selectedRange = NSRange(location: range.location - 1, length: 0)
        finishStructuralEdit(around: range.location - 1)
        return true
    }

    func isInImageParagraph(at location: Int) -> Bool {
        let storage = textView.textStorage
        guard storage.length > 0 else { return false }
        let nsString = storage.string as NSString
        let paragraph = nsString.paragraphRange(for: NSRange(location: min(location, nsString.length), length: 0))
        return blockInfo(of: paragraph).kind == .image
    }
}

extension BlockEditorEngine: UIGestureRecognizerDelegate {
    public nonisolated func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}
