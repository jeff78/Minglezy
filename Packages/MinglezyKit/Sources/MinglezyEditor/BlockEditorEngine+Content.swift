import MinglezyCore
import UIKit

/// Le contenu de l'éditeur : charger des blocs, les relire, et passer de l'un à l'autre.
extension BlockEditorEngine {
    // MARK: - Contenu

    /// Remplace tout le contenu de l'éditeur.
    public func load(_ blocks: [NoteBlock]) {
        // Une image ou un tableau est toujours suivi d'un paragraphe où continuer à écrire.
        var blocks = blocks
        if blocks.last?.kind.isAtomic == true { blocks.append(NoteBlock(kind: .paragraph)) }
        withApplying {
            let result = NSMutableAttributedString()
            for (index, block) in blocks.enumerated() {
                if index > 0 { result.append(NSAttributedString(string: "\n")) }
                result.append(attributedParagraph(for: block))
            }
            textView.attributedText = result
            textView.typingAttributes = BlockStyle.attributes(for: .paragraph)
        }
        normalize(in: nil)
        // Le contenu chargé est le point de départ : il n'y a rien à annuler avant lui.
        textView.undoManager?.removeAllActions()
        updateUndoItems()
        onEmptyChange?(textView.textStorage.length == 0)
        applyHighlights()
    }

    /// Surligne les paragraphes dont le texte est dans `highlightTexts`, et retire le surlignage des autres.
    func applyHighlights() {
        let storage = textView.textStorage
        let full = NSRange(location: 0, length: storage.length)
        var changed = false
        storage.enumerateAttribute(.backgroundColor, in: full) { value, _, _ in if value != nil { changed = true } }
        guard changed || !highlightTexts.isEmpty else { return }
        let selection = textView.selectedRange
        storage.beginEditing()
        storage.removeAttribute(.backgroundColor, range: full)
        if !highlightTexts.isEmpty {
            (storage.string as NSString).enumerateSubstrings(in: full, options: .byParagraphs) { text, range, _, _ in
                if let text, self.highlightTexts.contains(text) {
                    storage.addAttribute(.backgroundColor, value: UIColor.systemYellow.withAlphaComponent(0.3), range: range)
                }
            }
        }
        storage.endEditing()
        textView.selectedRange = selection
    }

    /// Remplace le contenu par une version fusionnée avec ce que d'autres ont écrit, sans déplacer le curseur ni le défilement
    /// (décision D113). Le curseur reste dans le même paragraphe, au même endroit, même si des paragraphes ont été ajoutés avant lui.
    /// Sans effet pendant une saisie en cours (texte composé).
    @discardableResult
    func reloadKeepingCaret(_ blocks: [NoteBlock]) -> Bool {
        guard textView.markedTextRange == nil else { return false }
        let paragraphs = (textView.textStorage.string as NSString).components(separatedBy: "\n")
        let selection = textView.selectedRange
        let offset = textView.contentOffset

        // Le paragraphe du curseur, et la place dans ce paragraphe.
        var index = 0
        var start = 0
        for (position, paragraph) in paragraphs.enumerated() {
            let length = (paragraph as NSString).length
            if selection.location <= start + length || position == paragraphs.count - 1 {
                index = position
                break
            }
            start += length + 1
        }
        let inside = min(max(0, selection.location - start), (paragraphs[index] as NSString).length)
        let selectedLength = selection.length

        load(blocks)

        let fresh = (textView.textStorage.string as NSString).components(separatedBy: "\n")
        // Le même paragraphe s'il existe encore (le plus proche de l'ancienne place), sinon la même place.
        let matching = fresh.indices.filter { fresh[$0] == paragraphs[index] }
        let target = matching.min { abs($0 - index) < abs($1 - index) } ?? min(index, fresh.count - 1)
        var location = 0
        for position in 0..<target { location += (fresh[position] as NSString).length + 1 }
        let targetLength = (fresh[target] as NSString).length
        location += min(inside, targetLength)
        let total = textView.textStorage.length
        // Jamais au milieu d'un emoji ou d'une lettre accentuée composée : la frappe suivante la couperait en deux (D147).
        var caret = min(location, total)
        if caret < total { caret = (textView.textStorage.string as NSString).rangeOfComposedCharacterSequence(at: caret).location }
        textView.selectedRange = NSRange(location: caret, length: min(selectedLength, max(0, total - caret)))
        textView.contentOffset = offset
        return true
    }

    /// Le contenu actuel sous forme de blocs.
    public func currentBlocks() -> [NoteBlock] {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        var blocks: [NoteBlock] = []
        var location = 0
        while true {
            let newline = nsString.range(of: "\n", options: [], range: NSRange(location: location, length: nsString.length - location))
            let hasNewline = newline.location != NSNotFound
            let contentEnd = hasNewline ? newline.location : nsString.length
            blocks.append(contentsOf: makeBlocks(forParagraph: NSRange(location: location, length: contentEnd - location)))
            guard hasNewline else { break }
            location = newline.location + 1
        }
        return uniqueLinks(in: blocks)
    }

    /// Une tâche n'est liée qu'à une seule case. Une ligne copiée et collée garderait le même lien : seule la première
    /// le garde, les suivantes redeviennent des cases ordinaires.
    func uniqueLinks(in blocks: [NoteBlock]) -> [NoteBlock] {
        var seen: Set<UUID> = []
        return blocks.map { block in
            guard let id = block.taskId, !seen.insert(id).inserted else { return block }
            var copy = block
            copy.taskId = nil
            return copy
        }
    }

    func makeBlocks(forParagraph content: NSRange) -> [NoteBlock] {
        guard content.length > 0 else { return [NoteBlock(kind: .paragraph)] }
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let attributes = storage.attributes(at: content.location, effectiveRange: nil)

        /// Le texte du paragraphe après son premier caractère (ou depuis son début), et les mises en forme qu'il porte.
        func textAndSpans(after prefix: Int) -> (text: String, spans: [NoteBlock.Span]) {
            var text = ""
            var length = 0
            var spans: [NoteBlock.Span] = []
            let range = NSRange(location: content.location + prefix, length: content.length - prefix)
            storage.enumerateAttributes(in: range) { attributes, run, _ in
                // Les pièces jointes qui se seraient glissées dans le texte (un collage) ne comptent pas.
                let piece = nsString.substring(with: run).replacingOccurrences(of: "\u{FFFC}", with: "")
                let format = InlineFormat(attributes: attributes)
                let pieceLength = (piece as NSString).length
                // Une mention intacte : la plage est exactement « @Nom ». Sinon ce n'est plus qu'un texte.
                let mention = Mention.parse(attributes[.inlineMention]).flatMap { $0.text == piece ? $0.id : nil }
                // Un lien vers une note intact, de même : la plage est exactement le texte du lien.
                let noteLink = Mention.parse(attributes[.inlineNoteLink]).flatMap { $0.text == piece ? $0.id : nil }
                let isCalculation = attributes[.inlineCalc] != nil
                if !format.style.isEmpty || format.color != nil || mention != nil || noteLink != nil || isCalculation, pieceLength > 0 {
                    spans.append(
                        NoteBlock.Span(
                            location: length, length: pieceLength, style: format.style, color: format.color,
                            mention: mention, noteLink: noteLink, isCalculation: isCalculation
                        )
                    )
                }
                text += piece
                length += pieceLength
            }
            return (text, NoteBlock.cleaned(spans, textLength: length))
        }

        if let marker = attributes[.attachment] as? MarkerAttachment {
            let (text, spans) = textAndSpans(after: 1)
            return [
                NoteBlock(
                    kind: marker.kind,
                    text: text,
                    isChecked: marker.isChecked,
                    taskId: marker.taskId,
                    spans: spans,
                    alignment: alignment(of: content)
                )
            ]
        }
        if let table = attributes[.attachment] as? TableAttachment {
            var result = [NoteBlock(
                    kind: .table,
                    cells: table.cells,
                    cellSpans: NoteBlock.cleanedCellSpans(table.cellSpans, cells: table.cells)
                )]
            // Du texte collé à un tableau ne doit jamais disparaître.
            let rest = textAndSpans(after: 1)
            if !rest.text.isEmpty { result.append(NoteBlock(kind: .paragraph, text: rest.text, spans: rest.spans)) }
            return result
        }
        if let card = attributes[.attachment] as? CardAttachment {
            var result = [card.block]
            // Du texte collé à une pièce jointe ne doit jamais disparaître.
            let rest = textAndSpans(after: 1)
            if !rest.text.isEmpty { result.append(NoteBlock(kind: .paragraph, text: rest.text, spans: rest.spans)) }
            return result
        }
        if let image = attributes[.attachment] as? ImageAttachment {
            var result = [NoteBlock(kind: .image, attachmentId: image.attachmentId)]
            // Du texte collé à une image ne doit jamais disparaître.
            let rest = textAndSpans(after: 1)
            if !rest.text.isEmpty { result.append(NoteBlock(kind: .paragraph, text: rest.text, spans: rest.spans)) }
            return result
        }
        let (text, spans) = textAndSpans(after: 0)
        return [NoteBlock(kind: blockInfo(of: content).kind, text: text, spans: spans, alignment: alignment(of: content))]
    }

    /// L'alignement d'un paragraphe : celui de son premier caractère, ou de la saisie à venir quand il est vide.
    func alignment(of paragraph: NSRange) -> NoteBlock.Alignment {
        let storage = textView.textStorage
        let raw: Any?
        if paragraph.length > 0, paragraph.location < storage.length {
            raw = storage.attribute(.blockAlignment, at: paragraph.location, effectiveRange: nil)
        } else {
            raw = textView.typingAttributes[.blockAlignment]
        }
        return (raw as? String).flatMap(NoteBlock.Alignment.init(rawValue:)) ?? .leading
    }

    func attributedParagraph(for block: NoteBlock) -> NSAttributedString {
        let result: NSMutableAttributedString
        var textStart = 0
        switch block.kind {
        case .image:
            let id = block.attachmentId ?? UUID()
            let image = block.attachmentId.flatMap(imageProvider)
            result = NSMutableAttributedString(attachment: ImageAttachment(id: id, image: image))
        case .table:
            result = NSMutableAttributedString(attachment: makeTableAttachment(cells: block.cells, spans: block.cellSpans))
        case .video, .audio, .file, .link, .place, .drawing, .graph:
            result = NSMutableAttributedString(attachment: makeCardAttachment(for: block))
        case .bullet, .numbered, .checkbox:
            result = NSMutableAttributedString(
                attachment: MarkerAttachment(kind: block.kind, isChecked: block.isChecked, taskId: block.taskId)
            )
            result.append(NSAttributedString(string: block.text))
            textStart = 1
        case .paragraph, .title, .heading, .subheading, .quote, .monospaced:
            result = NSMutableAttributedString(string: block.text)
        }
        let attributes = BlockStyle.attributes(for: block.kind, checked: block.isChecked, alignment: block.alignment)
        result.addAttributes(attributes, range: NSRange(location: 0, length: result.length))
        if !block.kind.isAtomic {
            for span in NoteBlock.cleaned(block.spans, textLength: (block.text as NSString).length) {
                let range = NSRange(location: textStart + span.location, length: span.length)
                if !span.style.isEmpty { result.addAttribute(.inlineStyle, value: span.style.rawValue, range: range) }
                if let color = span.color { result.addAttribute(.inlineColor, value: color.rawValue, range: range) }
                if let mention = span.mention, NSMaxRange(range) <= result.length {
                    let text = (result.string as NSString).substring(with: range)
                    result.addAttribute(.inlineMention, value: Mention.value(id: mention, text: text), range: range)
                }
                if span.isCalculation, NSMaxRange(range) <= result.length {
                    result.addAttribute(.inlineCalc, value: "1", range: range)
                }
                if let link = span.noteLink, NSMaxRange(range) <= result.length {
                    let text = (result.string as NSString).substring(with: range)
                    result.addAttribute(.inlineNoteLink, value: Mention.value(id: link, text: text), range: range)
                }
            }
        }
        return result
    }

    func markerString(
        kind: NoteBlock.Kind,
        checked: Bool,
        taskId: UUID? = nil,
        number: Int = 1,
        alignment: NoteBlock.Alignment = .leading
    ) -> NSAttributedString {
        let result = NSMutableAttributedString(
            attachment: MarkerAttachment(kind: kind, isChecked: checked, taskId: taskId, number: number)
        )
        result.addAttributes(
            BlockStyle.attributes(for: kind, checked: checked, alignment: alignment),
            range: NSRange(location: 0, length: result.length)
        )
        return result
    }
}
