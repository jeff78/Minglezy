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
                if !format.style.isEmpty || format.color != nil, pieceLength > 0 {
                    spans.append(NoteBlock.Span(location: length, length: pieceLength, style: format.style, color: format.color))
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
        case .video, .audio, .file, .link, .place, .drawing:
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
