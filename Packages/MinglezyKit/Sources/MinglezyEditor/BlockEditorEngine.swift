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
/// - le genre d'un paragraphe se déduit de son premier caractère (une puce, une case,
///   une image, ou l'attribut `blockKind` pour les intertitres) ;
/// - les puces et les cases sont des pièces jointes d'un caractère en début de paragraphe ;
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
        // Une image est toujours suivie d'un paragraphe où continuer à écrire.
        var blocks = blocks
        if blocks.last?.kind == .image { blocks.append(NoteBlock(kind: .paragraph)) }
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

        func text(after prefix: Int) -> String {
            let range = NSRange(location: content.location + prefix, length: content.length - prefix)
            return nsString.substring(with: range).replacingOccurrences(of: "\u{FFFC}", with: "")
        }

        if let marker = attributes[.attachment] as? MarkerAttachment {
            return [NoteBlock(kind: marker.kind, text: text(after: 1), isChecked: marker.isChecked, taskId: marker.taskId)]
        }
        if let image = attributes[.attachment] as? ImageAttachment {
            var result = [NoteBlock(kind: .image, attachmentId: image.attachmentId)]
            // Du texte collé à une image ne doit jamais disparaître.
            let rest = text(after: 1)
            if !rest.isEmpty { result.append(NoteBlock(kind: .paragraph, text: rest)) }
            return result
        }
        let isHeading = (attributes[.blockKind] as? String) == NoteBlock.Kind.heading.rawValue
        return [NoteBlock(kind: isHeading ? .heading : .paragraph, text: text(after: 0))]
    }

    func attributedParagraph(for block: NoteBlock) -> NSAttributedString {
        let result: NSMutableAttributedString
        switch block.kind {
        case .image:
            let id = block.attachmentId ?? UUID()
            let image = block.attachmentId.flatMap(imageProvider)
            result = NSMutableAttributedString(attachment: ImageAttachment(id: id, image: image))
        case .bullet, .checkbox:
            result = NSMutableAttributedString(
                attachment: MarkerAttachment(kind: block.kind, isChecked: block.isChecked, taskId: block.taskId)
            )
            result.append(NSAttributedString(string: block.text))
        case .paragraph, .heading:
            result = NSMutableAttributedString(string: block.text)
        }
        let attributes = BlockStyle.attributes(for: block.kind, checked: block.isChecked)
        result.addAttributes(attributes, range: NSRange(location: 0, length: result.length))
        return result
    }

    func markerString(kind: NoteBlock.Kind, checked: Bool, taskId: UUID? = nil) -> NSAttributedString {
        let result = NSMutableAttributedString(attachment: MarkerAttachment(kind: kind, isChecked: checked, taskId: taskId))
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
        if (attributes[.blockKind] as? String) == NoteBlock.Kind.heading.rawValue { return (.heading, false) }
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
            storage.addAttributes(BlockStyle.attributes(for: info.kind, checked: info.checked), range: paragraph)

            if info.kind == .bullet || info.kind == .checkbox {
                let marker = NSRange(location: paragraph.location, length: 1)
                // Une case liée à une tâche vivante garde la couleur d'accent, cochée ou non : c'est un signe qu'elle compte ailleurs.
                let isLinked = linkedTaskId(of: paragraph).map { linkedTasks[$0] != nil } ?? false
                storage.addAttribute(.foregroundColor, value: info.checked || isLinked ? UIColor.tintColor : UIColor.label, range: marker)
                let terminator = nsString.character(at: NSMaxRange(paragraph) - 1) == 10 ? 1 : 0
                let contentLength = paragraph.length - 1 - terminator
                if info.checked, contentLength > 0 {
                    let content = NSRange(location: paragraph.location + 1, length: contentLength)
                    storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: content)
                }
            }
            if info.kind != .image { applyLinks(in: paragraph) }
            location = NSMaxRange(paragraph)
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
        let nsString = textView.textStorage.string as NSString
        guard nsString.length > 0 else {
            textView.typingAttributes = BlockStyle.attributes(for: .paragraph)
            return
        }
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        guard paragraph.length > 0 else { return }
        let kind = blockInfo(of: paragraph).kind
        textView.typingAttributes = BlockStyle.attributes(for: kind == .image ? .paragraph : kind)
    }

    /// À appeler après une modification faite directement dans le texte, hors de la saisie.
    /// L'historique d'annulation de UIKit ne connaît pas ces changements, donc il est vidé
    /// pour ne jamais rejouer une action sur des positions devenues fausses.
    func finishStructuralEdit(around location: Int) {
        textView.undoManager?.removeAllActions()
        normalize(in: NSRange(location: location, length: 0))
        // Aucune notification n'est envoyée si la position ne change pas, donc on corrige ici.
        keepCaretAfterMarker()
        onEmptyChange?(textView.textStorage.length == 0)
        reportCaretContext()
        onChange?()
    }

    func reloadForTraitChange() {
        let blocks = currentBlocks()
        let selection = textView.selectedRange
        load(blocks)
        textView.selectedRange = NSRange(location: min(selection.location, textView.textStorage.length), length: 0)
    }

}
