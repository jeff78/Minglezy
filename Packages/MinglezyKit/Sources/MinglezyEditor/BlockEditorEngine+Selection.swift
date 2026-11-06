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

    /// Prévient l'écran quand le curseur entre dans une case à cocher ouverte, ou en sort, ou sur une case liée.
    func reportCaretContext() {
        onCaretOnOpenCheckboxChange?(openCheckboxTextAtCaret() != nil)
        onCaretLinkedTaskChange?(linkedTaskIdAtCaret())
    }

    /// La tâche liée à la case où se trouve le curseur, cochée ou non.
    public func linkedTaskIdAtCaret() -> UUID? {
        let storage = textView.textStorage
        guard storage.length > 0 else { return nil }
        let nsString = storage.string as NSString
        let location = min(textView.selectedRange.location, nsString.length)
        return linkedTaskId(of: nsString.paragraphRange(for: NSRange(location: location, length: 0)))
    }

    /// La tâche liée à la case qui ouvre ce paragraphe.
    func linkedTaskId(of paragraph: NSRange) -> UUID? {
        guard paragraph.length > 0, paragraph.location < textView.textStorage.length else { return nil }
        return (textView.textStorage.attribute(.attachment, at: paragraph.location, effectiveRange: nil) as? MarkerAttachment)?.taskId
    }

    /// Lie la case où se trouve le curseur à une tâche. Renvoie `false` si le curseur n'est pas dans une case.
    /// La modification passe par l'enregistrement automatique, comme toute autre.
    @discardableResult
    public func linkCheckboxAtCaret(to taskId: UUID) -> Bool {
        let storage = textView.textStorage
        guard storage.length > 0 else { return false }
        let nsString = storage.string as NSString
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        guard paragraph.length > 0,
            let marker = storage.attribute(.attachment, at: paragraph.location, effectiveRange: nil) as? MarkerAttachment,
            marker.kind == .checkbox
        else { return false }
        recordUndoPoint()
        storage.replaceCharacters(
            in: NSRange(location: paragraph.location, length: 1),
            with: markerString(kind: .checkbox, checked: marker.isChecked, taskId: taskId)
        )
        finishStructuralEdit(around: paragraph.location)
        return true
    }

    /// Met les cases liées dans l'état de leur tâche, sans que cela compte comme une modification de la note :
    /// rien n'est enregistré, la tâche étant la référence (D58). Les cases dont la tâche n'est pas dans `states`
    /// deviennent des cases ordinaires, sans changer d'état.
    public func applyLinkedTasks(_ states: [UUID: Bool]) {
        guard states != linkedTasks else { return }
        linkedTasks = states
        let storage = textView.textStorage
        guard storage.length > 0 else { return }

        struct Change {
            let range: NSRange
            let taskId: UUID
            let done: Bool
        }
        var changes: [Change] = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            guard let marker = value as? MarkerAttachment, marker.kind == .checkbox, let taskId = marker.taskId,
                let done = states[taskId], done != marker.isChecked
            else { return }
            changes.append(Change(range: range, taskId: taskId, done: done))
        }
        withApplying {
            storage.beginEditing()
            for change in changes.reversed() {
                let marker = markerString(kind: .checkbox, checked: change.done, taskId: change.taskId)
                storage.replaceCharacters(in: change.range, with: marker)
            }
            storage.endEditing()
        }
        // Remet en forme tous les paragraphes : la couleur de la case et le texte barré suivent l'état.
        normalize(in: nil)
        if !changes.isEmpty { textView.undoManager?.removeAllActions() }
        reportCaretContext()
    }
}
