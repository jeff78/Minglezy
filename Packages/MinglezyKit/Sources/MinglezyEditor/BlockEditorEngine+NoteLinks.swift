import MinglezyCore
import UIKit

/// Les liens vers une autre note (décision D119).
extension BlockEditorEngine {
    /// Les liens vers une note s'affichent en couleur d'accent et soulignés, en gris quand la note n'existe plus. Une plage dont le texte
    /// ne correspond plus au lien, parce qu'on y a tapé ou effacé un bout, n'est plus un lien.
    func applyNoteLinks(in content: NSRange) {
        guard content.length > 0 else { return }
        let storage = textView.textStorage
        var runs: [(range: NSRange, id: UUID?, valid: Bool)] = []
        storage.enumerateAttribute(.inlineNoteLink, in: content) { value, run, _ in
            guard let link = Mention.parse(value) else { return }
            runs.append((run, UUID(uuidString: link.id), (storage.string as NSString).substring(with: run) == link.text))
        }
        for run in runs {
            guard run.valid, let id = run.id else {
                storage.removeAttribute(.inlineNoteLink, range: run.range)
                continue
            }
            let isMissing = noteLinkStates[id] == .missing
            storage.addAttribute(.foregroundColor, value: isMissing ? UIColor.secondaryLabel : UIColor.tintColor, range: run.range)
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: run.range)
        }
    }

    /// Met à jour ce que montrent les liens vers une note : le titre actuel de la note visée, « Note verrouillée » si elle l'est.
    /// Un lien dont la note est introuvable garde son texte, en gris. Seul l'affichage change : la note n'est pas enregistrée pour autant,
    /// le nouveau texte part avec le prochain enregistrement.
    func setNoteLinkStates(_ states: [UUID: NoteLinkState]) {
        noteLinkStates = states
        guard textView.markedTextRange == nil else { return }
        let storage = textView.textStorage
        var changes: [(range: NSRange, id: String, text: String)] = []
        storage.enumerateAttribute(.inlineNoteLink, in: NSRange(location: 0, length: storage.length)) { value, run, _ in
            guard let link = Mention.parse(value), let id = UUID(uuidString: link.id),
                (storage.string as NSString).substring(with: run) == link.text
            else { return }
            let wanted: String? =
                switch states[id] {
                case .available(let title): title.isEmpty ? nil : title
                case .locked: String(localized: "Note verrouillée", bundle: .module)
                default: nil
                }
            if let wanted, wanted != link.text { changes.append((run, link.id, wanted)) }
        }
        withApplying {
            var selection = textView.selectedRange
            for change in changes.reversed() {
                var attributes = storage.attributes(at: change.range.location, effectiveRange: nil)
                attributes[.inlineNoteLink] = Mention.value(id: change.id, text: change.text)
                storage.replaceCharacters(in: change.range, with: NSAttributedString(string: change.text, attributes: attributes))
                let delta = (change.text as NSString).length - change.range.length
                if selection.location >= NSMaxRange(change.range) {
                    selection.location += delta
                } else if selection.location > change.range.location {
                    selection.location = change.range.location + (change.text as NSString).length
                }
            }
            textView.selectedRange = NSRange(location: min(selection.location, storage.length), length: 0)
        }
        normalize(in: nil)
    }
}
