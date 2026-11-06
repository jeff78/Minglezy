import MinglezyCore
import UIKit

/// Les paragraphes touchés par la sélection.
struct TouchedParagraphs {
    let selection: NSRange
    let block: NSRange
    let paragraphs: [NSRange]
}

extension BlockEditorEngine {
    // MARK: - Actions de la barre d'outils

    public func focus() {
        textView.becomeFirstResponder()
    }

    /// Passe les paragraphes sélectionnés à ce genre : intertitre, sous-intertitre, puce, numéro, case à cocher,
    /// citation ou bloc de texte. Si tous ont déjà ce genre, ils redeviennent des paragraphes.
    public func toggle(_ kind: NoteBlock.Kind) {
        guard kind.isTextKind || kind.hasMarker else { return }
        let paragraphs = selectedParagraphs().paragraphs
        guard !paragraphs.isEmpty else { return }
        let allAlready = paragraphs.allSatisfy { blockInfo(of: $0).kind == kind }
        setKind(allAlready ? .paragraph : kind)
    }

    /// Donne ce genre à tous les paragraphes sélectionnés. Les images et les tableaux restent ce qu'ils sont.
    public func setKind(_ target: NoteBlock.Kind) {
        guard target == .paragraph || target.isTextKind || target.hasMarker else { return }
        let storage = textView.textStorage
        let touched = selectedParagraphs()
        let (clamped, block, paragraphs) = (touched.selection, touched.block, touched.paragraphs)
        guard !paragraphs.isEmpty else { return }
        recordUndoPoint()

        let targetHasMarker = target.hasMarker

        var shift = 0
        var newLocation = clamped.location
        var newEnd = NSMaxRange(clamped)
        for original in paragraphs {
            let start = original.location + shift
            let hadMarker = blockInfo(of: NSRange(location: start, length: original.length)).kind.hasMarker
            if hadMarker {
                storage.deleteCharacters(in: NSRange(location: start, length: 1))
                shift -= 1
            }
            let remaining = original.length - (hadMarker ? 1 : 0)
            if remaining > 0 {
                storage.addAttribute(.blockKind, value: target.rawValue, range: NSRange(location: start, length: remaining))
            }
            if targetHasMarker {
                storage.insert(markerString(kind: target, checked: false), at: start)
                shift += 1
            }
            let delta = (targetHasMarker ? 1 : 0) - (hadMarker ? 1 : 0)
            if clamped.location > original.location { newLocation += delta }
            if NSMaxRange(clamped) > original.location { newEnd += delta }
        }

        let length = storage.length
        newLocation = min(max(0, newLocation), length)
        newEnd = min(max(newLocation, newEnd), length)
        textView.selectedRange = NSRange(location: newLocation, length: newEnd - newLocation)
        let inline = currentTypingInline()
        finishStructuralEdit(in: NSRange(location: newLocation, length: newEnd - newLocation))
        if block.length == 0 {
            // Paragraphe vide en fin de note : le genre passe par les attributs de saisie.
            textView.typingAttributes = BlockStyle.attributes(for: target, inline: inline)
        }
    }

    // MARK: - Gras, italique, souligné

    /// Met en gras, en italique ou souligne la sélection, ou la retire si tout ce qui est sélectionné l'a déjà.
    /// Sans sélection, le style s'applique à ce qui sera tapé ensuite.
    public func toggleInline(_ style: NoteBlock.Style) {
        let selection = textView.selectedRange
        if selection.length == 0 {
            var inline = currentTypingInline()
            if inline.contains(style) { inline.remove(style) } else { inline.insert(style) }
            typingInlineOverride = inline
            let kind = kindAtSelection()
            textView.typingAttributes = BlockStyle.attributes(for: kind.isAtomic ? .paragraph : kind, inline: inline)
            return
        }
        let ranges = contentRanges(in: selection)
        guard !ranges.isEmpty else { return }
        let removing = inlineStyle(in: ranges).contains(style)
        recordUndoPoint()
        let storage = textView.textStorage
        storage.beginEditing()
        for range in ranges {
            var changes: [(NSRange, NoteBlock.Style)] = []
            storage.enumerateAttribute(.inlineStyle, in: range) { value, run, _ in
                var current = NoteBlock.Style(rawValue: (value as? Int) ?? 0)
                if removing { current.remove(style) } else { current.insert(style) }
                changes.append((run, current))
            }
            for (run, value) in changes {
                if value.isEmpty {
                    storage.removeAttribute(.inlineStyle, range: run)
                } else {
                    storage.addAttribute(.inlineStyle, value: value.rawValue, range: run)
                }
            }
        }
        storage.endEditing()
        finishStructuralEdit(in: selection)
    }

    /// Le gras, l'italique et le souligné de la sélection (ceux qu'ont tous ses caractères), ou de la saisie à venir.
    public func currentInlineStyle() -> NoteBlock.Style {
        let selection = textView.selectedRange
        guard selection.length > 0 else { return currentTypingInline() }
        return inlineStyle(in: contentRanges(in: selection))
    }

    /// La mise en forme de ce qui sera tapé : celle que l'utilisateur vient de choisir sans sélection, sinon celle du
    /// caractère juste avant le curseur, ou du premier caractère quand le curseur est en début de paragraphe.
    func currentTypingInline() -> NoteBlock.Style {
        typingInlineOverride ?? inlineStyleAroundCaret()
    }

    private func inlineStyleAroundCaret() -> NoteBlock.Style {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        guard nsString.length > 0 else { return [] }
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        let markerLength = blockInfo(of: paragraph).kind.hasMarker ? 1 : 0
        let contentStart = paragraph.location + markerLength
        func style(at index: Int) -> NoteBlock.Style {
            guard index >= contentStart, index < nsString.length, nsString.character(at: index) != 10,
                storage.attribute(.attachment, at: index, effectiveRange: nil) == nil
            else { return [] }
            return NoteBlock.Style(rawValue: (storage.attribute(.inlineStyle, at: index, effectiveRange: nil) as? Int) ?? 0)
        }
        return location > contentStart ? style(at: location - 1) : style(at: location)
    }

    private func inlineStyle(in ranges: [NSRange]) -> NoteBlock.Style {
        var common: NoteBlock.Style?
        let storage = textView.textStorage
        for range in ranges {
            storage.enumerateAttribute(.inlineStyle, in: range) { value, _, _ in
                let style = NoteBlock.Style(rawValue: (value as? Int) ?? 0)
                common = common.map { $0.intersection(style) } ?? style
            }
        }
        return common ?? []
    }

    /// Les morceaux de texte de la sélection : sans puce, sans saut de ligne, sans image ni tableau.
    func contentRanges(in selection: NSRange) -> [NSRange] {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let end = min(NSMaxRange(selection), nsString.length)
        var ranges: [NSRange] = []
        var runStart: Int?
        var index = max(0, selection.location)
        while index < end {
            let isText = nsString.character(at: index) != 10 && storage.attribute(.attachment, at: index, effectiveRange: nil) == nil
            if isText {
                if runStart == nil { runStart = index }
            } else if let start = runStart {
                ranges.append(NSRange(location: start, length: index - start))
                runStart = nil
            }
            index += 1
        }
        if let start = runStart { ranges.append(NSRange(location: start, length: end - start)) }
        return ranges
    }

    /// Le genre du paragraphe où commence la sélection.
    func kindAtSelection() -> NoteBlock.Kind {
        let nsString = textView.textStorage.string as NSString
        guard nsString.length > 0 else { return .paragraph }
        let location = min(textView.selectedRange.location, nsString.length)
        return blockInfo(of: nsString.paragraphRange(for: NSRange(location: location, length: 0))).kind
    }

    /// La sélection, l'ensemble des paragraphes qu'elle touche, et chacun de ces paragraphes
    /// (sans les images ni les tableaux, qui n'ont pas de genre à changer).
    private func selectedParagraphs() -> TouchedParagraphs {
        let nsString = textView.textStorage.string as NSString
        let selection = textView.selectedRange
        let start = min(selection.location, nsString.length)
        let clamped = NSRange(location: start, length: min(selection.length, nsString.length - start))
        let block = nsString.paragraphRange(for: clamped)

        var paragraphs: [NSRange] = []
        var cursor = block.location
        repeat {
            let paragraph = nsString.paragraphRange(for: NSRange(location: cursor, length: 0))
            paragraphs.append(paragraph)
            cursor = NSMaxRange(paragraph)
        } while cursor < NSMaxRange(block)
        return TouchedParagraphs(
            selection: clamped,
            block: block,
            paragraphs: paragraphs.filter { !blockInfo(of: $0).kind.isAtomic }
        )
    }

    /// Insère une image dans son propre paragraphe, à la suite du paragraphe courant.
    public func insertImage(id: UUID, image: UIImage) {
        insertAtomicBlock(ImageAttachment(id: id, image: image), kind: .image)
    }

    /// Insère un tableau vide dans son propre paragraphe, à la suite du paragraphe courant.
    public func insertTable(rows: Int = 2, columns: Int = 2) {
        insertAtomicBlock(makeTableAttachment(cells: NoteBlock.table(rows: rows, columns: columns).cells), kind: .table)
    }

    /// Place une image ou un tableau dans un paragraphe à lui, et laisse le curseur dans le paragraphe qui suit.
    private func insertAtomicBlock(_ attachment: NSTextAttachment, kind: NoteBlock.Kind) {
        recordUndoPoint()
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        let terminated = paragraph.length > 0 && nsString.character(at: NSMaxRange(paragraph) - 1) == 10
        let contentEnd = NSMaxRange(paragraph) - (terminated ? 1 : 0)
        let isEmpty = contentEnd == paragraph.location

        let attributes = BlockStyle.attributes(for: kind)
        let block = NSMutableAttributedString(attachment: attachment)
        block.addAttributes(attributes, range: NSRange(location: 0, length: block.length))
        let newline = NSAttributedString(string: "\n", attributes: attributes)

        let insertion = NSMutableAttributedString()
        let position: Int
        let caret: Int
        if isEmpty {
            position = paragraph.location
            insertion.append(block)
            if !terminated { insertion.append(newline) }
            caret = position + 2
        } else {
            position = contentEnd
            insertion.append(newline)
            insertion.append(block)
            if !terminated { insertion.append(newline) }
            caret = position + 3
        }
        storage.replaceCharacters(in: NSRange(location: position, length: 0), with: insertion)
        textView.selectedRange = NSRange(location: min(caret, storage.length), length: 0)
        finishStructuralEdit(around: position)
        textView.scrollRangeToVisible(textView.selectedRange)
    }

    // MARK: - Tableaux

    func makeTableAttachment(cells: [[String]]) -> TableAttachment {
        let table = TableAttachment(cells: cells)
        table.onCellsChange = { [weak self] in self?.onChange?() }
        table.onAction = { [weak self, weak table] action in
            guard let self, let table else { return }
            self.perform(action, on: table)
        }
        return table
    }

    private func range(of table: TableAttachment) -> NSRange? {
        var found: NSRange?
        let storage = textView.textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, stop in
            if (value as? TableAttachment) === table {
                found = range
                stop.pointee = true
            }
        }
        return found
    }

    /// Ajoute ou retire une ligne ou une colonne, ou supprime le tableau. La pièce jointe est remplacée par une neuve :
    /// l'état d'avant reste intact dans l'historique d'annulation.
    func perform(_ action: TableAction, on table: TableAttachment) {
        guard let range = range(of: table) else { return }
        recordUndoPoint()
        let storage = textView.textStorage
        var cells = table.cells
        let columns = table.columnCount
        func padded(_ row: [String]) -> [String] { row + Array(repeating: "", count: columns - row.count) }
        cells = cells.map(padded)

        switch action {
        case .addRow(let after):
            cells.insert(Array(repeating: "", count: columns), at: min(max(after + 1, 0), cells.count))
        case .addColumn(let after):
            let index = min(max(after + 1, 0), columns)
            cells = cells.map { var row = $0; row.insert("", at: index); return row }
        case .deleteRow(let row):
            guard cells.count > 1, cells.indices.contains(row) else { return }
            cells.remove(at: row)
        case .deleteColumn(let column):
            guard columns > 1, column >= 0, column < columns else { return }
            cells = cells.map { var row = $0; row.remove(at: column); return row }
        case .deleteTable:
            let nsString = storage.string as NSString
            let paragraph = nsString.paragraphRange(for: range)
            storage.deleteCharacters(in: paragraph)
            textView.selectedRange = NSRange(location: min(paragraph.location, storage.length), length: 0)
            finishStructuralEdit(around: paragraph.location)
            return
        }

        let replacement = NSMutableAttributedString(attachment: makeTableAttachment(cells: cells))
        replacement.addAttributes(BlockStyle.attributes(for: .table), range: NSRange(location: 0, length: 1))
        storage.replaceCharacters(in: range, with: replacement)
        finishStructuralEdit(around: range.location)
    }

    // MARK: - Annuler et rétablir

    struct Snapshot {
        let text: NSAttributedString
        let selection: NSRange
    }

    func currentSnapshot() -> Snapshot {
        Snapshot(text: NSAttributedString(attributedString: textView.textStorage), selection: textView.selectedRange)
    }

    /// À appeler avant une modification faite directement dans le texte : garde l'état d'avant, et « Annuler » le rétablit.
    /// UIKit ne retient que la saisie. Le reste (changer le genre d'un paragraphe, le gras, un tableau) passe par là.
    func recordUndoPoint() {
        guard let manager = textView.undoManager else { return }
        let snapshot = currentSnapshot()
        manager.registerUndo(withTarget: self) { engine in
            MainActor.assumeIsolated { engine.restore(snapshot) }
        }
    }

    func restore(_ snapshot: Snapshot) {
        // Défaire une modification enregistre l'état actuel : c'est ce qui permet de la rétablir, et inversement.
        recordUndoPoint()
        let storage = textView.textStorage
        withApplying {
            storage.setAttributedString(snapshot.text)
            let location = min(snapshot.selection.location, storage.length)
            textView.selectedRange = NSRange(location: location, length: min(snapshot.selection.length, storage.length - location))
        }
        finishStructuralEdit(in: NSRange(location: 0, length: storage.length))
    }

    func observeUndoManager() {
        for name in [Notification.Name.NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(undoStateChanged), name: name, object: nil)
        }
    }

    @objc func undoStateChanged() {
        updateUndoItems()
    }

    func updateUndoItems() {
        undoItem?.isEnabled = textView.undoManager?.canUndo ?? false
        redoItem?.isEnabled = textView.undoManager?.canRedo ?? false
    }

    public func undo() {
        guard textView.undoManager?.canUndo == true else { return }
        textView.undoManager?.undo()
    }

    public func redo() {
        guard textView.undoManager?.canRedo == true else { return }
        textView.undoManager?.redo()
    }

    // MARK: - Barre d'outils du clavier

    func makeToolbar() -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        toolbar.autoresizingMask = .flexibleWidth

        func item(_ symbol: String, _ label: String, _ identifier: String, _ action: Selector) -> UIBarButtonItem {
            let button = UIBarButtonItem(image: UIImage(systemName: symbol), style: .plain, target: self, action: action)
            button.accessibilityLabel = label
            button.accessibilityIdentifier = identifier
            return button
        }

        // Le menu « Aa » porte le formatage et le tableau. La barre ne peut pas montrer beaucoup plus de sept boutons : au-delà,
        // iOS range les derniers dans un menu « … ».
        let format = UIBarButtonItem(
            image: UIImage(systemName: "textformat"),
            menu: UIMenu(children: [
                UIDeferredMenuElement.uncached { [weak self] completion in completion(self?.formatMenuItems() ?? []) }
            ])
        )
        format.accessibilityLabel = String(localized: "Mise en forme", bundle: .module)
        format.accessibilityIdentifier = "toolbar.format"

        // Les listes ont leur bouton : un toucher ouvre le choix entre puces et numéros.
        let lists = UIBarButtonItem(
            image: UIImage(systemName: "list.bullet"),
            menu: UIMenu(children: [
                UIAction(title: String(localized: "Liste à puces", bundle: .module), image: UIImage(systemName: "list.bullet")) {
                    [weak self] _ in self?.toggle(.bullet)
                },
                UIAction(title: String(localized: "Liste numérotée", bundle: .module), image: UIImage(systemName: "list.number")) {
                    [weak self] _ in self?.toggle(.numbered)
                },
            ])
        )
        lists.accessibilityLabel = String(localized: "Listes", bundle: .module)
        lists.accessibilityIdentifier = "toolbar.lists"

        let undo = item("arrow.uturn.backward", String(localized: "Annuler", bundle: .module), "toolbar.undo", #selector(undoTapped))
        let redo = item("arrow.uturn.forward", String(localized: "Rétablir", bundle: .module), "toolbar.redo", #selector(redoTapped))
        undoItem = undo
        redoItem = redo
        undo.isEnabled = false
        redo.isEnabled = false

        toolbar.items = [
            format,
            item("checklist", String(localized: "Liste à cocher", bundle: .module), "toolbar.checkbox", #selector(checkboxTapped)),
            lists,
            item("photo", String(localized: "Ajouter une image", bundle: .module), "toolbar.image", #selector(imageTapped)),
            undo,
            redo,
            item(
                "keyboard.chevron.compact.down",
                String(localized: "Fermer le clavier", bundle: .module),
                "toolbar.dismiss",
                #selector(dismissTapped)
            ),
        ]
        return toolbar
    }

    /// Le menu « Aa » : le genre du paragraphe, puis le gras, l'italique et le souligné, puis le tableau.
    /// Une coche montre ce que la sélection a déjà.
    func formatMenuItems() -> [UIMenuElement] {
        let kind = kindAtSelection()
        let inline = currentInlineStyle()

        func block(_ title: String, _ symbol: String, _ target: NoteBlock.Kind) -> UIAction {
            UIAction(title: title, image: UIImage(systemName: symbol), state: kind == target ? .on : .off) { [weak self] _ in
                if target == .paragraph { self?.setKind(.paragraph) } else { self?.toggle(target) }
            }
        }
        func style(_ title: String, _ symbol: String, _ value: NoteBlock.Style) -> UIAction {
            UIAction(title: title, image: UIImage(systemName: symbol), state: inline.contains(value) ? .on : .off) {
                [weak self] _ in self?.toggleInline(value)
            }
        }

        return [
            UIMenu(options: .displayInline, children: [
                block(String(localized: "Intertitre", bundle: .module), "textformat.size.larger", .heading),
                block(String(localized: "Sous-intertitre", bundle: .module), "textformat.size", .subheading),
                block(String(localized: "Texte", bundle: .module), "textformat", .paragraph),
                block(String(localized: "Bloc de texte", bundle: .module), "chevron.left.forwardslash.chevron.right", .monospaced),
                block(String(localized: "Citation", bundle: .module), "text.quote", .quote),
            ]),
            UIMenu(options: .displayInline, children: [
                style(String(localized: "Gras", bundle: .module), "bold", .bold),
                style(String(localized: "Italique", bundle: .module), "italic", .italic),
                style(String(localized: "Souligné", bundle: .module), "underline", .underline),
            ]),
            UIMenu(options: .displayInline, children: [
                UIAction(title: String(localized: "Tableau", bundle: .module), image: UIImage(systemName: "tablecells")) {
                    [weak self] _ in self?.insertTable()
                }
            ]),
        ]
    }

    @objc func checkboxTapped() { toggle(.checkbox) }
    @objc func imageTapped() { onRequestImage?() }
    @objc func undoTapped() { undo() }
    @objc func redoTapped() { redo() }
    @objc func dismissTapped() { textView.resignFirstResponder() }

    // MARK: - Cases à cocher

    @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
        toggleCheckboxIfTapped(at: recognizer.location(in: textView))
    }

    private func toggleCheckboxIfTapped(at point: CGPoint) {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        guard nsString.length > 0, let position = textView.closestPosition(to: point) else { return }
        let offset = textView.offset(from: textView.beginningOfDocument, to: position)
        let paragraph = nsString.paragraphRange(for: NSRange(location: min(offset, nsString.length - 1), length: 0))
        guard let marker = storage.attribute(.attachment, at: paragraph.location, effectiveRange: nil) as? MarkerAttachment,
            marker.kind == .checkbox,
            let start = textView.position(from: textView.beginningOfDocument, offset: paragraph.location)
        else { return }

        let caret = textView.caretRect(for: start)
        let minimumX = textView.textContainerInset.left + textView.textContainer.lineFragmentPadding
        guard point.x <= minimumX + max(BlockStyle.markerWidth, 44), abs(point.y - caret.midY) <= max(caret.height, 22) else {
            return
        }
        toggleCheckbox(atParagraphStart: paragraph.location)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Coche ou décoche la case qui commence à cette position.
    func toggleCheckbox(atParagraphStart location: Int) {
        let storage = textView.textStorage
        guard location < storage.length,
            let marker = storage.attribute(.attachment, at: location, effectiveRange: nil) as? MarkerAttachment,
            marker.kind == .checkbox
        else { return }
        recordUndoPoint()
        withApplying {
            storage.replaceCharacters(
                in: NSRange(location: location, length: 1),
                with: markerString(kind: .checkbox, checked: !marker.isChecked, taskId: marker.taskId)
            )
        }
        finishStructuralEdit(around: location)
        // Une case liée à une tâche vivante la termine ou la rouvre. La tâche fait foi, la case n'en est que le reflet.
        if let taskId = marker.taskId, linkedTasks[taskId] != nil {
            onLinkedCheckboxToggle?(taskId, !marker.isChecked)
        }
    }
}
