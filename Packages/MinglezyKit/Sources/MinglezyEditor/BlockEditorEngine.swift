import MinglezyCore
import UIKit

/// Vue de texte de l'éditeur. Peut prendre le focus dès son apparition.
public final class BlockTextView: UITextView {
    public var focusOnAppear = false

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, focusOnAppear else { return }
        focusOnAppear = false
        Task { @MainActor [weak self] in
            _ = self?.becomeFirstResponder()
        }
    }
}

/// Moteur de l'éditeur de notes.
///
/// Un seul `UITextView` TextKit 2 porte toute la note. Chaque paragraphe du texte
/// correspond à un bloc :
/// - le genre d'un paragraphe se déduit de son premier caractère (une puce, un numéro, une case,
///   une image, un tableau, ou l'attribut `blockKind` pour les intertitres, citations et blocs de texte) ;
/// - les puces, numéros et cases sont des pièces jointes d'un caractère en début de paragraphe ;
/// - le gras, l'italique et le souligné sont l'attribut `inlineStyle` des caractères touchés ;
/// - après chaque modification, seuls les paragraphes touchés sont remis en forme.
@MainActor
public final class BlockEditorEngine: NSObject {
    public let textView: BlockTextView
    var imageProvider: (UUID) -> UIImage?
    var onChange: (() -> Void)?
    var onEmptyChange: ((Bool) -> Void)?
    var onCaretOnOpenCheckboxChange: ((Bool) -> Void)?
    var onCaretLinkedTaskChange: ((UUID?) -> Void)?
    var onLinkedCheckboxToggle: ((UUID, Bool) -> Void)?
    var onRequestImage: (() -> Void)?
    /// L'état des tâches liées à une case de cette note, par identifiant (vrai si la tâche est faite). Une case dont la
    /// tâche n'y figure pas, parce qu'elle est supprimée ou pas encore arrivée, se comporte comme une case ordinaire.
    var linkedTasks: [UUID: Bool] = [:]

    var isApplying = false
    var pendingEdit: NSRange?
    var pendingFull = false
    var previousSelectionLocation = 0
    let layoutDelegate = BlockLayoutDelegate()
    /// Le style choisi sans sélection (gras, italique, souligné), valable jusqu'à ce que le curseur bouge.
    var typingInlineOverride: NoteBlock.Style?
    var undoItem: UIBarButtonItem?
    var redoItem: UIBarButtonItem?
    let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    public init(imageProvider: @escaping (UUID) -> UIImage? = { _ in nil }) {
        self.imageProvider = imageProvider
        textView = BlockTextView(usingTextLayoutManager: true)
        super.init()

        textView.delegate = self
        textView.backgroundColor = .clear
        textView.font = BlockStyle.bodyFont
        textView.adjustsFontForContentSizeCategory = true
        textView.allowsEditingTextAttributes = false
        textView.alwaysBounceVertical = true
        textView.keyboardDismissMode = .interactive
        textView.textContainerInset = UIEdgeInsets(top: 8, left: 16, bottom: 120, right: 16)
        textView.textContainer.lineFragmentPadding = 0
        textView.typingAttributes = BlockStyle.attributes(for: .paragraph)
        textView.accessibilityIdentifier = "note.body"
        // Sans étiquette, VoiceOver ne dirait rien d'une note encore vide.
        textView.accessibilityLabel = String(localized: "Contenu de la note", bundle: .module)
        textView.inputAccessoryView = makeToolbar()
        textView.textLayoutManager?.delegate = layoutDelegate
        observeUndoManager()

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.delegate = self
        textView.addGestureRecognizer(tap)

        textView.registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { [weak self] (_: BlockTextView, _) in
            self?.reloadForTraitChange()
        }
    }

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
    private func uniqueLinks(in blocks: [NoteBlock]) -> [NoteBlock] {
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
            storage.enumerateAttribute(.inlineStyle, in: range) { value, run, _ in
                // Les pièces jointes qui se seraient glissées dans le texte (un collage) ne comptent pas.
                let piece = nsString.substring(with: run).replacingOccurrences(of: "\u{FFFC}", with: "")
                let style = NoteBlock.Style(rawValue: (value as? Int) ?? 0)
                let pieceLength = (piece as NSString).length
                if !style.isEmpty, pieceLength > 0 {
                    spans.append(NoteBlock.Span(location: length, length: pieceLength, style: style))
                }
                text += piece
                length += pieceLength
            }
            return (text, NoteBlock.cleaned(spans, textLength: length))
        }

        if let marker = attributes[.attachment] as? MarkerAttachment {
            let (text, spans) = textAndSpans(after: 1)
            return [NoteBlock(kind: marker.kind, text: text, isChecked: marker.isChecked, taskId: marker.taskId, spans: spans)]
        }
        if let table = attributes[.attachment] as? TableAttachment {
            var result = [NoteBlock(kind: .table, cells: table.cells)]
            // Du texte collé à un tableau ne doit jamais disparaître.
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
        return [NoteBlock(kind: blockInfo(of: content).kind, text: text, spans: spans)]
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
            result = NSMutableAttributedString(attachment: makeTableAttachment(cells: block.cells))
        case .bullet, .numbered, .checkbox:
            result = NSMutableAttributedString(
                attachment: MarkerAttachment(kind: block.kind, isChecked: block.isChecked, taskId: block.taskId)
            )
            result.append(NSAttributedString(string: block.text))
            textStart = 1
        case .paragraph, .heading, .subheading, .quote, .monospaced:
            result = NSMutableAttributedString(string: block.text)
        }
        let attributes = BlockStyle.attributes(for: block.kind, checked: block.isChecked)
        result.addAttributes(attributes, range: NSRange(location: 0, length: result.length))
        if !block.kind.isAtomic {
            for span in NoteBlock.cleaned(block.spans, textLength: (block.text as NSString).length) {
                result.addAttribute(.inlineStyle, value: span.style.rawValue, range: NSRange(location: textStart + span.location, length: span.length))
            }
        }
        return result
    }

    func markerString(kind: NoteBlock.Kind, checked: Bool, taskId: UUID? = nil, number: Int = 1) -> NSAttributedString {
        let result = NSMutableAttributedString(
            attachment: MarkerAttachment(kind: kind, isChecked: checked, taskId: taskId, number: number)
        )
        result.addAttributes(BlockStyle.attributes(for: kind, checked: checked), range: NSRange(location: 0, length: result.length))
        return result
    }

    // MARK: - Remise en forme

    func withApplying(_ body: () -> Void) {
        let was = isApplying
        isApplying = true
        body()
        isApplying = was
    }

    /// Genre et état d'un paragraphe, déduits de son premier caractère.
    func blockInfo(of paragraph: NSRange) -> (kind: NoteBlock.Kind, checked: Bool) {
        guard paragraph.length > 0 else { return (.paragraph, false) }
        let attributes = textView.textStorage.attributes(at: paragraph.location, effectiveRange: nil)
        if let marker = attributes[.attachment] as? MarkerAttachment { return (marker.kind, marker.isChecked) }
        if attributes[.attachment] is ImageAttachment { return (.image, false) }
        if attributes[.attachment] is TableAttachment { return (.table, false) }
        if let kind = (attributes[.blockKind] as? String).flatMap(NoteBlock.Kind.init(rawValue:)), kind.isTextKind {
            return (kind, false)
        }
        return (.paragraph, false)
    }

    /// Remet en forme les paragraphes touchés par une modification. `nil` remet tout en forme.
    func normalize(in dirty: NSRange?) {
        let storage = textView.textStorage
        guard storage.length > 0 else { return }
        withApplying {
            var selection = textView.selectedRange
            storage.beginEditing()
            var scope = dirty.map(expandedToParagraphs) ?? NSRange(location: 0, length: storage.length)
            let removed = removeStrayMarkers(in: scope, selection: &selection)
            scope.length = max(0, scope.length - removed)
            renumberLists()
            restyleParagraphs(in: scope)
            storage.endEditing()
            if textView.selectedRange != selection {
                textView.selectedRange =
                    min(selection.location, storage.length) == selection.location
                    ? selection
                    : NSRange(location: storage.length, length: 0)
            }
            updateTypingAttributes()
        }
    }

    /// Étend une zone d'un caractère de chaque côté, puis aux paragraphes entiers.
    func expandedToParagraphs(_ range: NSRange) -> NSRange {
        let storage = textView.textStorage
        let length = storage.length
        guard length > 0 else { return NSRange(location: 0, length: 0) }
        let location = min(range.location, length)
        let start = max(0, location - 1)
        let end = min(length, location + range.length + 1)
        return (storage.string as NSString).paragraphRange(for: NSRange(location: start, length: max(0, end - start)))
    }

    /// Une puce ou une case n'a de sens qu'en début de paragraphe. Si elle se retrouve ailleurs,
    /// par exemple après la fusion de deux paragraphes, elle est retirée.
    func removeStrayMarkers(in scope: NSRange, selection: inout NSRange) -> Int {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        var strays: [NSRange] = []
        storage.enumerateAttribute(.attachment, in: scope, options: [.reverse]) { value, range, _ in
            guard value is MarkerAttachment, range.location > 0, nsString.character(at: range.location - 1) != 10 else { return }
            strays.append(range)
        }
        for range in strays {
            storage.deleteCharacters(in: range)
            if selection.location > range.location { selection.location -= range.length }
        }
        return strays.reduce(0) { $0 + $1.length }
    }

    func restyleParagraphs(in scope: NSRange) {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        var location = scope.location
        let end = min(NSMaxRange(scope), nsString.length)
        while location < end {
            let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
            let info = blockInfo(of: paragraph)
            storage.removeAttribute(.strikethroughStyle, range: paragraph)
            storage.removeAttribute(.underlineStyle, range: paragraph)
            storage.addAttributes(BlockStyle.attributes(for: info.kind, checked: info.checked), range: paragraph)

            let terminator = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10 ? 1 : 0
            let markerLength = info.kind.hasMarker ? 1 : 0
            let content = NSRange(
                location: paragraph.location + markerLength,
                length: max(0, paragraph.length - markerLength - terminator)
            )
            if info.kind.isAtomic {
                storage.removeAttribute(.inlineStyle, range: paragraph)
            } else {
                // Le saut de ligne et la puce ne portent jamais de mise en forme.
                if terminator == 1 { storage.removeAttribute(.inlineStyle, range: NSRange(location: NSMaxRange(paragraph) - 1, length: 1)) }
                if markerLength == 1 { storage.removeAttribute(.inlineStyle, range: NSRange(location: paragraph.location, length: 1)) }
                applyInlineStyles(in: content, kind: info.kind)
            }

            if info.kind.hasMarker {
                let marker = NSRange(location: paragraph.location, length: 1)
                // Une case liée à une tâche vivante garde la couleur d'accent, cochée ou non : c'est un signe qu'elle compte ailleurs.
                let isLinked = linkedTaskId(of: paragraph).map { linkedTasks[$0] != nil } ?? false
                storage.addAttribute(.foregroundColor, value: info.checked || isLinked ? UIColor.tintColor : UIColor.label, range: marker)
                if info.checked, content.length > 0 {
                    storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: content)
                }
            }
            if !info.kind.isAtomic { applyLinks(in: paragraph) }
            location = NSMaxRange(paragraph)
        }
    }

    /// Donne aux caractères de `content` la police et le soulignement que demande leur attribut `inlineStyle`.
    func applyInlineStyles(in content: NSRange, kind: NoteBlock.Kind) {
        guard content.length > 0 else { return }
        let storage = textView.textStorage
        storage.enumerateAttribute(.inlineStyle, in: content) { value, run, _ in
            let style = NoteBlock.Style(rawValue: (value as? Int) ?? 0)
            guard !style.isEmpty else { return }
            storage.addAttribute(.font, value: BlockStyle.font(for: kind, style: style), range: run)
            if style.contains(.underline) {
                storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: run)
            }
        }
    }

    /// Les éléments d'une liste numérotée se suivent : 1, 2, 3. Un paragraphe d'un autre genre recommence la liste.
    /// Le numéro n'est pas enregistré, il se recalcule ici après chaque modification.
    func renumberLists() {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        var location = 0
        var count = 0
        var changes: [(range: NSRange, number: Int)] = []
        while location < nsString.length {
            let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
            if let marker = storage.attribute(.attachment, at: paragraph.location, effectiveRange: nil) as? MarkerAttachment,
                marker.kind == .numbered
            {
                count += 1
                if marker.number != count { changes.append((NSRange(location: paragraph.location, length: 1), count)) }
            } else {
                count = 0
            }
            location = NSMaxRange(paragraph)
        }
        for change in changes {
            let marker = markerString(kind: .numbered, checked: false, number: change.number)
            storage.replaceCharacters(in: change.range, with: marker)
        }
    }

    func applyLinks(in range: NSRange) {
        let storage = textView.textStorage
        storage.removeAttribute(.link, range: range)
        guard let detector = linkDetector else { return }
        detector.enumerateMatches(in: storage.string, options: [], range: range) { match, _, _ in
            guard let match, let url = match.url else { return }
            storage.addAttribute(.link, value: url, range: match.range)
        }
    }

    func updateTypingAttributes() {
        guard textView.markedTextRange == nil else { return }
        let inline = currentTypingInline()
        let nsString = textView.textStorage.string as NSString
        guard nsString.length > 0 else {
            textView.typingAttributes = BlockStyle.attributes(for: .paragraph, inline: inline)
            return
        }
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        guard paragraph.length > 0 else { return }
        let kind = blockInfo(of: paragraph).kind
        textView.typingAttributes = BlockStyle.attributes(for: kind.isAtomic ? .paragraph : kind, inline: inline)
    }

    /// À appeler après une modification faite directement dans le texte, hors de la saisie.
    /// L'historique d'annulation de UIKit ne connaît pas ces changements : chaque commande appelle d'abord
    /// `recordUndoPoint()`, qui garde l'état d'avant pour que « Annuler » le rétablisse.
    func finishStructuralEdit(around location: Int) {
        finishStructuralEdit(in: NSRange(location: location, length: 0))
    }

    func finishStructuralEdit(in range: NSRange) {
        normalize(in: range)
        // Aucune notification n'est envoyée si la position ne change pas, donc on corrige ici.
        keepCaretAfterMarker()
        onEmptyChange?(textView.textStorage.length == 0)
        reportCaretContext()
        updateUndoItems()
        onChange?()
    }

    func reloadForTraitChange() {
        let blocks = currentBlocks()
        let selection = textView.selectedRange
        load(blocks)
        textView.selectedRange = NSRange(location: min(selection.location, textView.textStorage.length), length: 0)
    }

}
