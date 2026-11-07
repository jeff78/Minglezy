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
            if text.isEmpty, safe.length == 1, handleDeleteAfterAtomicBlock(in: safe) { return false }
            if !text.isEmpty, text != "\n", safe.length == 0, isInAtomicParagraph(at: safe.location) { return false }
        }

        let edit = NSRange(location: safe.location, length: (text as NSString).length)
        if pendingEdit == nil { pendingEdit = edit } else { pendingFull = true }
        // « @ » au début d'un mot : l'écran propose les personnes du partage (décision D113, jalon 5).
        if canMention, text == "@", safe.length == 0, textView.markedTextRange == nil {
            let startsWord = start == 0 || " \n\t".contains(nsString.substring(with: NSRange(location: start - 1, length: 1)))
            if startsWord { DispatchQueue.main.async { [weak self] in self?.onRequestMention?() } }
        }
        // « = » ou « ? » à la fin d'une ligne : un calcul ou une équation à résoudre (décision D119).
        pendingCalcTrigger = nil
        if !isReadOnly, text == "=" || text == "?", safe.length == 0, textView.markedTextRange == nil {
            let paragraph = nsString.paragraphRange(for: NSRange(location: start, length: 0))
            let terminated = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10
            if start == NSMaxRange(paragraph) - (terminated ? 1 : 0) { pendingCalcTrigger = text }
        }
        // « >> » au début d'un mot : l'écran propose les notes à lier (décision D119).
        if !isReadOnly, text == ">", safe.length == 0, textView.markedTextRange == nil, start >= 1,
            nsString.substring(with: NSRange(location: start - 1, length: 1)) == ">"
        {
            let startsWord = start == 1 || " \n\t".contains(nsString.substring(with: NSRange(location: start - 2, length: 1)))
            if startsWord { DispatchQueue.main.async { [weak self] in self?.onRequestNoteLink?() } }
        }
        return true
    }

    public func textViewDidChange(_ textView: UITextView) {
        guard !isApplying else { return }
        if textView.markedTextRange == nil {
            let dirty = pendingFull ? nil : pendingEdit
            pendingEdit = nil
            pendingFull = false
            // Ce qu'on tape à côté d'une mention n'en fait pas partie.
            if let dirty, dirty.length > 0, NSMaxRange(dirty) <= textView.textStorage.length {
                textView.textStorage.removeAttribute(.inlineMention, range: dirty)
                textView.textStorage.removeAttribute(.inlineNoteLink, range: dirty)
                textView.textStorage.removeAttribute(.inlineCalc, range: dirty)
            }
            normalize(in: dirty)
            // Le résultat d'un calcul s'écrit après « = », et tous les résultats suivent les nombres qui ont changé.
            let trigger = pendingCalcTrigger
            pendingCalcTrigger = nil
            if let trigger { insertCalcResult(afterTyping: trigger) }
            recalculate()
        }
        onEmptyChange?(textView.textStorage.length == 0)
        reportCaretContext()
        updateUndoItems()
        onChange?()
    }

    public func textViewDidChangeSelection(_ textView: UITextView) {
        guard !isApplying else { return }
        let selection = textView.selectedRange
        // Le curseur a bougé : le style choisi pour la suite ne vaut plus, on reprend celui du texte autour.
        typingInlineOverride = nil
        updateTypingAttributes()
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

    /// Touche Entrée dans une liste ou un titre. Renvoie `true` si le moteur a géré la saisie.
    func handleReturn(in range: NSRange) -> Bool {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let paragraph = nsString.paragraphRange(for: NSRange(location: range.location, length: 0))
        var info = blockInfo(of: paragraph)
        let alignment = alignment(of: paragraph)
        // Un dernier paragraphe vide n'a aucun caractère pour porter son genre : il est dans les attributs de saisie.
        if paragraph.length == 0, let raw = textView.typingAttributes[.blockKind] as? String,
            let kind = NoteBlock.Kind(rawValue: raw), kind.isTextKind
        {
            info.kind = kind
        }

        switch info.kind {
        case .bullet, .numbered, .checkbox:
            let terminator = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10 ? 1 : 0
            let contentLength = paragraph.length - 1 - terminator
            if contentLength == 0, range.length == 0 {
                // Entrée sur un élément vide : on sort de la liste.
                recordUndoPoint()
                storage.replaceCharacters(in: NSRange(location: paragraph.location, length: 1), with: "")
                textView.selectedRange = NSRange(location: paragraph.location, length: 0)
                finishStructuralEdit(around: paragraph.location)
                return true
            }
            recordUndoPoint()
            let target = NSRange(location: max(range.location, paragraph.location + 1), length: range.length)
            let insertion = NSMutableAttributedString(string: "\n", attributes: BlockStyle.attributes(for: info.kind, alignment: alignment))
            insertion.append(markerString(kind: info.kind, checked: false, alignment: alignment))
            storage.replaceCharacters(in: target, with: insertion)
            textView.selectedRange = NSRange(location: target.location + insertion.length, length: 0)
            finishStructuralEdit(around: target.location)
            return true

        case .title, .heading, .subheading:
            recordUndoPoint()
            let atStart = range.location == paragraph.location && paragraph.length > 1
            let newline = NSAttributedString(
                string: "\n",
                attributes: BlockStyle.attributes(for: atStart ? .paragraph : info.kind, alignment: alignment)
            )
            storage.replaceCharacters(in: range, with: newline)
            let next = range.location + 1
            if !atStart, next < storage.length {
                // Le texte après le curseur devient un paragraphe normal.
                let tail = (storage.string as NSString).paragraphRange(for: NSRange(location: next, length: 0))
                storage.addAttribute(.blockKind, value: NoteBlock.Kind.paragraph.rawValue, range: tail)
            }
            textView.selectedRange = NSRange(location: next, length: 0)
            finishStructuralEdit(around: range.location)
            textView.typingAttributes = BlockStyle.attributes(
                for: atStart ? info.kind : .paragraph,
                format: currentTypingFormat(),
                alignment: alignment
            )
            return true

        case .quote, .monospaced:
            // Entrée continue la citation ou le bloc, sauf sur une ligne vide : on en sort.
            let terminator = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10 ? 1 : 0
            recordUndoPoint()
            if paragraph.length - terminator == 0, range.length == 0 {
                if paragraph.length > 0 {
                    storage.addAttributes(BlockStyle.attributes(for: .paragraph, alignment: alignment), range: paragraph)
                }
                textView.selectedRange = NSRange(location: range.location, length: 0)
                finishStructuralEdit(around: range.location)
                textView.typingAttributes = BlockStyle.attributes(for: .paragraph, format: currentTypingFormat(), alignment: alignment)
            } else {
                let format = currentTypingFormat()
                storage.replaceCharacters(
                    in: range,
                    with: NSAttributedString(string: "\n", attributes: BlockStyle.attributes(for: info.kind, alignment: alignment))
                )
                textView.selectedRange = NSRange(location: range.location + 1, length: 0)
                finishStructuralEdit(around: range.location)
                textView.typingAttributes = BlockStyle.attributes(for: info.kind, format: format, alignment: alignment)
            }
            return true

        case .paragraph, .image, .table, .video, .audio, .file, .link, .place, .drawing, .graph:
            return false
        }
    }

    /// Retour arrière au début du paragraphe qui suit une image ou un tableau : le bloc est supprimé.
    /// « Annuler » le rend.
    func handleDeleteAfterAtomicBlock(in range: NSRange) -> Bool {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        guard range.location > 0, range.location < nsString.length, nsString.character(at: range.location) == 10,
            let attachment = storage.attribute(.attachment, at: range.location - 1, effectiveRange: nil),
            attachment is ImageAttachment || attachment is TableAttachment || attachment is CardAttachment
        else { return false }
        recordUndoPoint()
        storage.replaceCharacters(in: NSRange(location: range.location - 1, length: 2), with: "")
        textView.selectedRange = NSRange(location: range.location - 1, length: 0)
        finishStructuralEdit(around: range.location - 1)
        return true
    }

    func isInAtomicParagraph(at location: Int) -> Bool {
        let storage = textView.textStorage
        guard storage.length > 0 else { return false }
        let nsString = storage.string as NSString
        let paragraph = nsString.paragraphRange(for: NSRange(location: min(location, nsString.length), length: 0))
        return blockInfo(of: paragraph).kind.isAtomic
    }

    // MARK: Menu d'édition

    /// Ajoute gras, italique et souligné au menu qui s'ouvre sur un texte sélectionné.
    public func textView(
        _ textView: UITextView,
        editMenuForTextIn range: NSRange,
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        guard range.length > 0, !contentRanges(in: range).isEmpty else { return nil }
        let format = UIMenu(
            title: String(localized: "Mise en forme", bundle: .module),
            image: UIImage(systemName: "textformat"),
            children: inlineMenuElements()
        )
        return UIMenu(children: [format] + suggestedActions)
    }
}

// MARK: - Mise en page des citations et des blocs de texte

/// Une barre à gauche d'une citation, un fond arrondi derrière un bloc de texte : les deux se dessinent
/// dans le fragment de mise en page du paragraphe, que TextKit 2 laisse remplacer.
/// Séparé du moteur : TextKit appelle ce délégué sans acteur, et il n'a besoin d'aucun état.
final class BlockLayoutDelegate: NSObject, NSTextLayoutManagerDelegate {
    func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager,
        textLayoutFragmentFor location: any NSTextLocation,
        in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        let fragment = NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange)
        guard let paragraph = textElement as? NSTextParagraph,
            paragraph.attributedString.length > 0,
            let raw = paragraph.attributedString.attribute(.blockKind, at: 0, effectiveRange: nil) as? String,
            let kind = NoteBlock.Kind(rawValue: raw)
        else { return fragment }
        switch kind {
        case .quote: return BlockDecorationFragment(textElement: textElement, range: textElement.elementRange, kind: .quote)
        case .monospaced: return BlockDecorationFragment(textElement: textElement, range: textElement.elementRange, kind: .monospaced)
        default: return fragment
        }
    }
}

final class BlockDecorationFragment: NSTextLayoutFragment {
    private let kind: NoteBlock.Kind

    init(textElement: NSTextElement, range: NSTextRange?, kind: NoteBlock.Kind) {
        self.kind = kind
        super.init(textElement: textElement, range: range)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    /// Le dessin déborde un peu du paragraphe, pour que les blocs voisins se touchent sans trou.
    override var renderingSurfaceBounds: CGRect {
        super.renderingSurfaceBounds.union(CGRect(origin: .zero, size: layoutFragmentFrame.size).insetBy(dx: -4, dy: -4))
    }

    override func draw(at point: CGPoint, in context: CGContext) {
        let frame = layoutFragmentFrame
        context.saveGState()
        switch kind {
        case .quote:
            context.setFillColor(UIColor.tertiaryLabel.cgColor)
            context.addPath(UIBezierPath(roundedRect: CGRect(x: point.x, y: point.y, width: 3, height: frame.height), cornerRadius: 1.5).cgPath)
            context.fillPath()
        case .monospaced:
            context.setFillColor(UIColor.secondarySystemFill.cgColor)
            // Le fond prend toute la largeur du texte, pas seulement celle de la ligne.
            let width = textLayoutManager?.textContainer?.size.width ?? frame.width
            context.addPath(UIBezierPath(roundedRect: CGRect(x: point.x, y: point.y, width: width, height: frame.height), cornerRadius: 6).cgPath)
            context.fillPath()
        default:
            break
        }
        context.restoreGState()
        super.draw(at: point, in: context)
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
