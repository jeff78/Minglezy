import MinglezyCore
import UIKit

/// Vue de texte de l'éditeur. Peut prendre le focus dès son apparition, et répond aux raccourcis clavier
/// de mise en forme (⌘B, ⌘I, ⌘U, ⇧⌘X).
public final class BlockTextView: UITextView {
    public var focusOnAppear = false
    /// Appelé par un raccourci clavier de mise en forme.
    var onStyleShortcut: ((NoteBlock.Style) -> Void)?

    override public func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, focusOnAppear else { return }
        focusOnAppear = false
        Task { @MainActor [weak self] in
            _ = self?.becomeFirstResponder()
        }
    }

    /// ⌘B, ⌘I, ⌘U et ⇧⌘X, pour qui a un clavier matériel.
    override public var keyCommands: [UIKeyCommand]? {
        let strike = UIKeyCommand(
            title: String(localized: "Barré", bundle: .module),
            action: #selector(strikethroughShortcut),
            input: "x",
            modifierFlags: [.command, .shift]
        )
        strike.wantsPriorityOverSystemBehavior = true
        func standard(_ title: String, _ input: String, _ action: Selector) -> UIKeyCommand {
            let command = UIKeyCommand(title: title, action: action, input: input, modifierFlags: .command)
            command.wantsPriorityOverSystemBehavior = true
            return command
        }
        return (super.keyCommands ?? []) + [
            standard(String(localized: "Gras", bundle: .module), "b", #selector(boldShortcut)),
            standard(String(localized: "Italique", bundle: .module), "i", #selector(italicShortcut)),
            standard(String(localized: "Souligné", bundle: .module), "u", #selector(underlineShortcut)),
            strike,
        ]
    }

    @objc private func boldShortcut() { onStyleShortcut?(.bold) }
    @objc private func italicShortcut() { onStyleShortcut?(.italic) }
    @objc private func underlineShortcut() { onStyleShortcut?(.underline) }
    @objc private func strikethroughShortcut() { onStyleShortcut?(.strikethrough) }
}

/// Moteur de l'éditeur de notes.
///
/// Un seul `UITextView` TextKit 2 porte toute la note. Chaque paragraphe du texte
/// correspond à un bloc :
/// - le genre d'un paragraphe se déduit de son premier caractère (une puce, un numéro, une case,
///   une image, un tableau, ou l'attribut `blockKind` pour les titres, citations et blocs de texte) ;
/// - les puces, numéros et cases sont des pièces jointes d'un caractère en début de paragraphe ;
/// - le gras, l'italique, le souligné et le barré sont l'attribut `inlineStyle` des caractères touchés,
///   la couleur est `inlineColor`, l'alignement `blockAlignment` ;
/// - après chaque modification, seuls les paragraphes touchés sont remis en forme.
@MainActor
public final class BlockEditorEngine: NSObject {
    public let textView: BlockTextView
    var imageProvider: (UUID) -> UIImage?
    var media: EditorMedia
    var onOpenAttachment: ((NoteBlock) -> Void)?
    /// Appelé par « Transcription » dans le menu d'un son. `nil` : la transcription n'est pas proposée (note verrouillée, décision D119).
    var onTranscribeAttachment: ((NoteBlock) -> Void)?
    /// Appelé par « Renommer » dans le menu d'un son. `nil` : le menu ne le propose pas (note en lecture seule).
    var onRenameAttachment: ((NoteBlock) -> Void)?
    var onChange: (() -> Void)?
    var onEmptyChange: ((Bool) -> Void)?
    /// Annuler, puis rétablir : vrai quand c'est possible.
    var onUndoStateChange: ((Bool, Bool) -> Void)?
    /// Vrai quand le contenu a le clavier.
    var onEditingChange: ((Bool) -> Void)?
    var onCaretLinkedTaskChange: ((UUID?) -> Void)?
    var onLinkedCheckboxToggle: ((UUID, Bool) -> Void)?
    var onRequestImage: (() -> Void)?
    /// L'état des tâches liées à une case de cette note, par identifiant (vrai si la tâche est faite). Une case dont la
    /// tâche n'y figure pas, parce qu'elle est supprimée ou pas encore arrivée, se comporte comme une case ordinaire.
    var linkedTasks: [UUID: Bool] = [:]

    /// Vrai pour une note qu'on peut lire sans la modifier (décision D113). À fixer avant `load` pour que les tableaux le sachent.
    var isReadOnly = false {
        didSet {
            guard isReadOnly != oldValue else { return }
            textView.isEditable = !isReadOnly
            // Sans écriture possible, pas de barre de mise en forme au-dessus du clavier : on la garde pour la rendre ensuite.
            if isReadOnly {
                hiddenToolbar = textView.inputAccessoryView
                textView.inputAccessoryView = nil
            } else {
                textView.inputAccessoryView = hiddenToolbar ?? textView.inputAccessoryView
                hiddenToolbar = nil
            }
            textView.reloadInputViews()
        }
    }
    private var hiddenToolbar: UIView?
    /// Les paragraphes que d'autres ont modifiés depuis qu'on a vu la note : ils sont surlignés (décision D113, jalon 4). Ce n'est
    /// qu'un affichage, rien n'en est enregistré dans la note.
    var highlightTexts: Set<String> = []
    /// Appelé quand l'utilisateur tape « @ » au début d'un mot dans une note partagée : l'écran propose les personnes.
    var onRequestMention: (() -> Void)?
    /// Vrai quand la note est partagée avec des personnes qu'on peut mentionner.
    var canMention = false
    /// Vrai quand un « = » ou un « ? » tapé écrit son résultat (D129). Les résultats déjà écrits se recalculent toujours.
    var allowsNewCalculations = true
    /// Appelé quand un calcul aurait écrit son résultat, mais que les nouveaux calculs ne sont pas permis.
    var onCalculationBlocked: (() -> Void)?
    /// Appelé quand l'utilisateur tape « >> » au début d'un mot : l'écran propose les notes à lier (décision D119).
    var onRequestNoteLink: (() -> Void)?
    /// Appelé quand l'utilisateur touche un lien vers une note.
    var onOpenNoteLink: ((UUID) -> Void)?
    /// Ce que devient la note visée par chaque lien : son titre actuel, verrouillée, ou introuvable.
    var noteLinkStates: [UUID: NoteLinkState] = [:]

    /// Le caractère qui vient d'être tapé à la fin d'une ligne et peut déclencher un calcul : « = » ou « ? » (décision D119).
    var pendingCalcTrigger: String?
    var isApplying = false
    var pendingEdit: NSRange?
    var pendingFull = false
    var previousSelectionLocation = 0
    let layoutDelegate = BlockLayoutDelegate()
    /// La mise en forme choisie sans sélection (gras, couleur…), valable jusqu'à ce que le curseur bouge.
    var typingInlineOverride: InlineFormat?
    let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    public init(imageProvider: @escaping (UUID) -> UIImage? = { _ in nil }, media: EditorMedia = .none) {
        self.imageProvider = imageProvider
        self.media = media
        textView = BlockTextView(usingTextLayoutManager: true)
        super.init()

        textView.delegate = self
        textView.onStyleShortcut = { [weak self] style in self?.toggleInline(style) }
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
        if let card = attributes[.attachment] as? CardAttachment { return (card.block.kind, false) }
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
            let alignment = info.kind.isAtomic ? NoteBlock.Alignment.leading : alignment(of: paragraph)
            storage.removeAttribute(.strikethroughStyle, range: paragraph)
            storage.removeAttribute(.underlineStyle, range: paragraph)
            if alignment == .leading { storage.removeAttribute(.blockAlignment, range: paragraph) }
            storage.addAttributes(BlockStyle.attributes(for: info.kind, checked: info.checked, alignment: alignment), range: paragraph)

            let terminator = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10 ? 1 : 0
            let markerLength = info.kind.hasMarker ? 1 : 0
            let content = NSRange(
                location: paragraph.location + markerLength,
                length: max(0, paragraph.length - markerLength - terminator)
            )
            if info.kind.isAtomic {
                storage.removeAttribute(.inlineStyle, range: paragraph)
                storage.removeAttribute(.inlineColor, range: paragraph)
            } else {
                // Le saut de ligne et la puce ne portent jamais de mise en forme.
                if terminator == 1 { removeInlineFormat(in: NSRange(location: NSMaxRange(paragraph) - 1, length: 1)) }
                if markerLength == 1 { removeInlineFormat(in: NSRange(location: paragraph.location, length: 1)) }
                applyInlineStyles(in: content, kind: info.kind)
                applyMentions(in: content)
                applyNoteLinks(in: content)
                applyCalcResults(in: content)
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

    /// Donne aux caractères de `content` la police, le soulignement, le barré et la couleur que demandent leurs attributs
    /// `inlineStyle` et `inlineColor`.
    func applyInlineStyles(in content: NSRange, kind: NoteBlock.Kind) {
        guard content.length > 0 else { return }
        let storage = textView.textStorage
        var runs: [(NSRange, InlineFormat)] = []
        storage.enumerateAttributes(in: content) { attributes, run, _ in
            let format = InlineFormat(attributes: attributes)
            if !format.style.isEmpty || format.color != nil { runs.append((run, format)) }
        }
        for (run, format) in runs {
            if !format.style.isEmpty {
                storage.addAttribute(.font, value: BlockStyle.font(for: kind, style: format.style), range: run)
            }
            if format.style.contains(.underline) {
                storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: run)
            }
            if format.style.contains(.strikethrough) {
                storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: run)
            }
            if let color = format.color {
                storage.addAttribute(.foregroundColor, value: BlockStyle.uiColor(for: color), range: run)
            }
        }
    }

    /// Les mentions s'affichent en couleur d'accent et en gras. Une plage dont le texte ne correspond plus à la mention, parce qu'on y a
    /// tapé ou effacé un bout, n'est plus une mention : on lui retire l'attribut.
    func applyMentions(in content: NSRange) {
        guard content.length > 0 else { return }
        let storage = textView.textStorage
        var runs: [(range: NSRange, valid: Bool)] = []
        storage.enumerateAttribute(.inlineMention, in: content) { value, run, _ in
            guard let mention = Mention.parse(value) else { return }
            runs.append((run, (storage.string as NSString).substring(with: run) == mention.text))
        }
        for run in runs {
            guard run.valid else {
                storage.removeAttribute(.inlineMention, range: run.range)
                continue
            }
            storage.addAttribute(.foregroundColor, value: UIColor.tintColor, range: run.range)
            if let font = storage.attribute(.font, at: run.range.location, effectiveRange: nil) as? UIFont,
                let bold = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitBold))
            {
                storage.addAttribute(.font, value: UIFont(descriptor: bold, size: font.pointSize), range: run.range)
            }
        }
    }

    func removeInlineFormat(in range: NSRange) {
        textView.textStorage.removeAttribute(.inlineStyle, range: range)
        textView.textStorage.removeAttribute(.inlineColor, range: range)
    }

    func paragraphRange(startingAt location: Int) -> NSRange {
        (textView.textStorage.string as NSString).paragraphRange(for: NSRange(location: location, length: 0))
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
            let marker = markerString(
                kind: .numbered,
                checked: false,
                number: change.number,
                alignment: alignment(of: paragraphRange(startingAt: change.range.location))
            )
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
        let format = currentTypingFormat()
        let nsString = textView.textStorage.string as NSString
        guard nsString.length > 0 else {
            textView.typingAttributes = BlockStyle.attributes(for: .paragraph, format: format)
            return
        }
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        guard paragraph.length > 0 else {
            // Paragraphe vide en fin de note : il garde le genre déjà choisi et prend l'alignement du paragraphe d'avant,
            // car UIKit ne reporte pas nos attributs personnalisés d'un paragraphe au suivant.
            guard location > 0 else { return }
            let kind = (textView.typingAttributes[.blockKind] as? String).flatMap(NoteBlock.Kind.init(rawValue:)) ?? .paragraph
            textView.typingAttributes = BlockStyle.attributes(
                for: kind.isTextKind ? kind : .paragraph,
                format: format,
                alignment: alignment(of: paragraphRange(startingAt: location - 1))
            )
            return
        }
        let kind = blockInfo(of: paragraph).kind
        textView.typingAttributes = BlockStyle.attributes(
            for: kind.isAtomic ? .paragraph : kind,
            format: format,
            alignment: alignment(of: paragraph)
        )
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
