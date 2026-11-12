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

    /// Passe les paragraphes sélectionnés à ce genre : titre, sous-titre, titre secondaire, puce, numéro, case à cocher,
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
            let alignment = alignment(of: NSRange(location: start, length: original.length))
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
                storage.insert(markerString(kind: target, checked: false, alignment: alignment), at: start)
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
        let format = currentTypingFormat()
        let alignment = alignment(of: block)
        finishStructuralEdit(in: NSRange(location: newLocation, length: newEnd - newLocation))
        if block.length == 0 {
            // Paragraphe vide en fin de note : le genre passe par les attributs de saisie.
            textView.typingAttributes = BlockStyle.attributes(for: target, format: format, alignment: alignment)
        }
    }

    // MARK: - Alignement

    /// Aligne les paragraphes sélectionnés. Les images et les tableaux gardent leur place.
    public func setAlignment(_ alignment: NoteBlock.Alignment) {
        let storage = textView.textStorage
        let touched = selectedParagraphs()
        guard !touched.paragraphs.isEmpty else { return }
        recordUndoPoint()
        for paragraph in touched.paragraphs {
            if alignment == .leading {
                storage.removeAttribute(.blockAlignment, range: paragraph)
            } else {
                storage.addAttribute(.blockAlignment, value: alignment.rawValue, range: paragraph)
            }
        }
        let format = currentTypingFormat()
        let kind = kindAtSelection()
        finishStructuralEdit(in: touched.block)
        if touched.block.length == 0 {
            // Paragraphe vide en fin de note : l'alignement passe par les attributs de saisie.
            textView.typingAttributes = BlockStyle.attributes(for: kind, format: format, alignment: alignment)
        }
    }

    /// L'alignement du paragraphe où commence la sélection.
    public func currentAlignment() -> NoteBlock.Alignment {
        let nsString = textView.textStorage.string as NSString
        let location = min(textView.selectedRange.location, nsString.length)
        return alignment(of: nsString.paragraphRange(for: NSRange(location: location, length: 0)))
    }

    // MARK: - Gras, italique, souligné, barré, couleur

    /// Met en gras, en italique, souligne ou barre la sélection, ou le retire si tout ce qui est sélectionné l'a déjà.
    /// Sans sélection, le style s'applique à ce qui sera tapé ensuite.
    public func toggleInline(_ style: NoteBlock.Style) {
        let selection = textView.selectedRange
        if selection.length == 0 {
            var format = currentTypingFormat()
            if format.style.contains(style) { format.style.remove(style) } else { format.style.insert(style) }
            setTypingFormat(format)
            return
        }
        let ranges = contentRanges(in: selection)
        guard !ranges.isEmpty else { return }
        let removing = commonFormat(in: ranges).style.contains(style)
        editFormats(in: ranges, selection: selection) { format in
            if removing { format.style.remove(style) } else { format.style.insert(style) }
        }
    }

    /// Colore la sélection, ou ce qui sera tapé ensuite. `nil` rend la couleur ordinaire.
    public func setTextColor(_ color: NoteBlock.TextColor?) {
        let selection = textView.selectedRange
        if selection.length == 0 {
            var format = currentTypingFormat()
            format.color = color
            setTypingFormat(format)
            return
        }
        let ranges = contentRanges(in: selection)
        guard !ranges.isEmpty else { return }
        editFormats(in: ranges, selection: selection) { $0.color = color }
    }

    /// Le gras, l'italique, le souligné et le barré de la sélection (ceux qu'ont tous ses caractères), ou de la saisie à venir.
    public func currentInlineStyle() -> NoteBlock.Style {
        let selection = textView.selectedRange
        guard selection.length > 0 else { return currentTypingFormat().style }
        return commonFormat(in: contentRanges(in: selection)).style
    }

    /// La couleur de la sélection si tous ses caractères l'ont, ou de la saisie à venir.
    public func currentTextColor() -> NoteBlock.TextColor? {
        let selection = textView.selectedRange
        guard selection.length > 0 else { return currentTypingFormat().color }
        return commonFormat(in: contentRanges(in: selection)).color
    }

    /// La mise en forme de ce qui sera tapé : celle que l'utilisateur vient de choisir sans sélection, sinon celle du
    /// caractère juste avant le curseur, ou du premier caractère quand le curseur est en début de paragraphe.
    func currentTypingFormat() -> InlineFormat {
        typingInlineOverride ?? formatAroundCaret()
    }

    private func setTypingFormat(_ format: InlineFormat) {
        typingInlineOverride = format
        let kind = kindAtSelection()
        textView.typingAttributes = BlockStyle.attributes(
            for: kind.isAtomic ? .paragraph : kind,
            format: format,
            alignment: currentAlignment()
        )
    }

    private func formatAroundCaret() -> InlineFormat {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        guard nsString.length > 0 else { return InlineFormat() }
        let location = min(textView.selectedRange.location, nsString.length)
        let paragraph = nsString.paragraphRange(for: NSRange(location: location, length: 0))
        let markerLength = blockInfo(of: paragraph).kind.hasMarker ? 1 : 0
        let contentStart = paragraph.location + markerLength
        func format(at index: Int) -> InlineFormat {
            guard index >= contentStart, index < nsString.length, nsString.character(at: index) != 10,
                storage.attribute(.attachment, at: index, effectiveRange: nil) == nil
            else { return InlineFormat() }
            return InlineFormat(attributes: storage.attributes(at: index, effectiveRange: nil))
        }
        return location > contentStart ? format(at: location - 1) : format(at: location)
    }

    /// Ce que tous les caractères de ces plages ont en commun : le même style, la même couleur.
    private func commonFormat(in ranges: [NSRange]) -> InlineFormat {
        var common: InlineFormat?
        let storage = textView.textStorage
        for range in ranges {
            storage.enumerateAttributes(in: range) { attributes, _, _ in
                let format = InlineFormat(attributes: attributes)
                guard var current = common else {
                    common = format
                    return
                }
                current.style.formIntersection(format.style)
                if current.color != format.color { current.color = nil }
                common = current
            }
        }
        return common ?? InlineFormat()
    }

    /// Change la mise en forme de ces plages, point d'annulation compris.
    private func editFormats(in ranges: [NSRange], selection: NSRange, _ transform: (inout InlineFormat) -> Void) {
        recordUndoPoint()
        let storage = textView.textStorage
        storage.beginEditing()
        for range in ranges {
            var changes: [(NSRange, InlineFormat)] = []
            storage.enumerateAttributes(in: range) { attributes, run, _ in
                var format = InlineFormat(attributes: attributes)
                transform(&format)
                changes.append((run, format))
            }
            for (run, format) in changes {
                if format.style.isEmpty {
                    storage.removeAttribute(.inlineStyle, range: run)
                } else {
                    storage.addAttribute(.inlineStyle, value: format.style.rawValue, range: run)
                }
                if let color = format.color {
                    storage.addAttribute(.inlineColor, value: color.rawValue, range: run)
                } else {
                    storage.removeAttribute(.inlineColor, range: run)
                }
            }
        }
        storage.endEditing()
        finishStructuralEdit(in: selection)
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

    /// Insère une vidéo, un son, un fichier, un lien, un lieu ou un dessin dans son propre paragraphe, à la suite du paragraphe courant.
    public func insertAttachment(_ block: NoteBlock) {
        guard block.kind.isAtomic, block.kind != .image, block.kind != .table else { return }
        insertAtomicBlock(makeCardAttachment(for: block), kind: block.kind)
    }

    /// Insère une mention « @Nom » au curseur, suivie d'une espace. Si l'utilisateur vient de taper « @ », il est remplacé.
    func insertMention(id: String, name: String) {
        guard !isReadOnly else { return }
        recordUndoPoint()
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let caret = min(textView.selectedRange.location, nsString.length)
        var range = NSRange(location: caret, length: 0)
        if caret > 0, nsString.substring(with: NSRange(location: caret - 1, length: 1)) == "@" {
            range = NSRange(location: caret - 1, length: 1)
        }
        let text = "@" + name
        var base = textView.typingAttributes
        base[.inlineMention] = ""
        let inserted = NSMutableAttributedString(string: text, attributes: base)
        inserted.addAttribute(.inlineMention, value: Mention.value(id: id, text: text), range: NSRange(location: 0, length: inserted.length))
        inserted.append(NSAttributedString(string: " ", attributes: base))
        withApplying {
            storage.replaceCharacters(in: range, with: inserted)
            textView.selectedRange = NSRange(location: range.location + inserted.length, length: 0)
        }
        normalize(in: NSRange(location: range.location, length: inserted.length))
        onEmptyChange?(storage.length == 0)
        updateUndoItems()
        onChange?()
    }

    /// Insère un lien vers une note au curseur, suivi d'une espace. Si l'utilisateur vient de taper « >> », il est remplacé.
    func insertNoteLink(id: UUID, title: String) {
        guard !isReadOnly, !title.isEmpty else { return }
        recordUndoPoint()
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        let caret = min(textView.selectedRange.location, nsString.length)
        var range = NSRange(location: caret, length: 0)
        if caret >= 2, nsString.substring(with: NSRange(location: caret - 2, length: 2)) == ">>" {
            range = NSRange(location: caret - 2, length: 2)
        }
        var base = textView.typingAttributes
        base[.inlineMention] = ""
        base[.inlineNoteLink] = ""
        let inserted = NSMutableAttributedString(string: title, attributes: base)
        inserted.addAttribute(
            .inlineNoteLink, value: Mention.value(id: id.uuidString, text: title), range: NSRange(location: 0, length: inserted.length)
        )
        inserted.append(NSAttributedString(string: " ", attributes: base))
        withApplying {
            storage.replaceCharacters(in: range, with: inserted)
            textView.selectedRange = NSRange(location: range.location + inserted.length, length: 0)
        }
        noteLinkStates[id] = .available(title: title)
        normalize(in: NSRange(location: range.location, length: inserted.length))
        onEmptyChange?(storage.length == 0)
        updateUndoItems()
        onChange?()
    }

    /// Les liens vers une note du texte, sans doublon.
    func noteLinkIds() -> [UUID] {
        var seen: Set<UUID> = []
        var ids: [UUID] = []
        let storage = textView.textStorage
        storage.enumerateAttribute(.inlineNoteLink, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
            if let link = Mention.parse(value), let id = UUID(uuidString: link.id), seen.insert(id).inserted { ids.append(id) }
        }
        return ids
    }

    /// Un toucher sur un lien vers une note l'ouvre.
    private func openNoteLinkIfTapped(at point: CGPoint) {
        let storage = textView.textStorage
        guard storage.length > 0, let position = textView.closestPosition(to: point) else { return }
        let offset = textView.offset(from: textView.beginningOfDocument, to: position)
        for index in [offset, offset - 1] where index >= 0 && index < storage.length {
            var range = NSRange()
            guard let link = Mention.parse(storage.attribute(.inlineNoteLink, at: index, effectiveRange: &range)),
                let id = UUID(uuidString: link.id),
                let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
                let end = textView.position(from: start, offset: range.length),
                let textRange = textView.textRange(from: start, to: end)
            else { continue }
            if textView.selectionRects(for: textRange).contains(where: { $0.rect.insetBy(dx: -4, dy: -4).contains(point) }) {
                onOpenNoteLink?(id)
                return
            }
        }
    }

    func makeCardAttachment(for block: NoteBlock) -> CardAttachment {
        let card = CardAttachment(block: block, media: media)
        card.onOpen = { [weak self] block in self?.onOpenAttachment?(block) }
        card.onDelete = { [weak self] card in self?.remove(card) }
        card.onTranscribe = { [weak self] block in self?.onTranscribeAttachment?(block) }
        card.canTranscribe = { [weak self] in self?.onTranscribeAttachment != nil }
        card.onRename = { [weak self] block in self?.onRenameAttachment?(block) }
        card.canRename = { [weak self] in self?.onRenameAttachment != nil }
        return card
    }

    /// Refait les cartes dont le fichier vient de changer, par exemple un dessin repris. Les cartes se remettent à leur bonne
    /// hauteur, et `update` peut changer le bloc au passage (la taille d'un dessin). La note est enregistrée par l'appelant,
    /// rien n'entre dans l'historique d'annulation.
    func reloadAttachments(id: UUID, update: (inout NoteBlock) -> Void = { _ in }) {
        let storage = textView.textStorage
        var found: [(range: NSRange, block: NoteBlock)] = []
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            if let card = value as? CardAttachment, card.block.attachmentId == id { found.append((range, card.block)) }
        }
        guard !found.isEmpty else { return }
        storage.beginEditing()
        for item in found {
            var block = item.block
            update(&block)
            storage.addAttribute(.attachment, value: makeCardAttachment(for: block), range: item.range)
        }
        storage.endEditing()
    }

    /// Retire la pièce jointe et son paragraphe. « Annuler » la rend.
    func remove(_ card: CardAttachment) {
        guard let range = range(ofAttachment: card) else { return }
        let storage = textView.textStorage
        recordUndoPoint()
        let paragraph = (storage.string as NSString).paragraphRange(for: range)
        storage.deleteCharacters(in: paragraph)
        textView.selectedRange = NSRange(location: min(paragraph.location, storage.length), length: 0)
        finishStructuralEdit(around: paragraph.location)
    }

    private func range(ofAttachment attachment: NSTextAttachment) -> NSRange? {
        var found: NSRange?
        let storage = textView.textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, range, stop in
            if (value as? NSTextAttachment) === attachment {
                found = range
                stop.pointee = true
            }
        }
        return found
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

    func makeTableAttachment(cells: [[String]], spans: [[[NoteBlock.Span]]] = []) -> TableAttachment {
        let table = TableAttachment(cells: cells, spans: spans)
        table.isReadOnly = isReadOnly
        table.onCellsChange = { [weak self] in self?.onChange?() }
        table.onHeightChange = { [weak self] in
            // Une cellule a gagné ou perdu une ligne : la note replace ce qui suit le tableau.
            guard let manager = self?.textView.textLayoutManager else { return }
            manager.invalidateLayout(for: manager.documentRange)
        }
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
        let storage = textView.textStorage
        let columns = table.columnCount

        if case .deleteTable = action {
            recordUndoPoint()
            let paragraph = (storage.string as NSString).paragraphRange(for: range)
            storage.deleteCharacters(in: paragraph)
            textView.selectedRange = NSRange(location: min(paragraph.location, storage.length), length: 0)
            finishStructuralEdit(around: paragraph.location)
            return
        }

        // Le texte des cellules et leur mise en forme suivent le même chemin : même rangée, même colonne.
        func transform<T>(_ grid: [[T]], blank: T) -> [[T]]? {
            var grid = grid
            switch action {
            case .addRow(let after):
                grid.insert(Array(repeating: blank, count: columns), at: min(max(after + 1, 0), grid.count))
            case .addColumn(let after):
                let index = min(max(after + 1, 0), columns)
                grid = grid.map { var row = $0; row.insert(blank, at: index); return row }
            case .deleteRow(let row):
                guard grid.count > 1, grid.indices.contains(row) else { return nil }
                grid.remove(at: row)
            case .deleteColumn(let column):
                guard columns > 1, column >= 0, column < columns else { return nil }
                grid = grid.map { var row = $0; row.remove(at: column); return row }
            case .deleteTable:
                return nil
            }
            return grid
        }
        guard let cells = transform(table.cells, blank: ""), let spans = transform(table.cellSpans, blank: []) else { return }

        recordUndoPoint()
        let replacement = NSMutableAttributedString(attachment: makeTableAttachment(cells: cells, spans: spans))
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
        // Pendant la saisie, annuler et rétablir s'affichent en haut de l'écran, comme dans Notes (D134).
        for name in [UITextView.textDidBeginEditingNotification, UITextView.textDidEndEditingNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(editingStateChanged), name: name, object: textView)
        }
    }

    @objc func editingStateChanged() {
        onEditingChange?(textView.isFirstResponder)
        updateUndoItems()
    }

    @objc func undoStateChanged() {
        updateUndoItems()
    }

    func updateUndoItems() {
        onUndoStateChange?(textView.undoManager?.canUndo ?? false, textView.undoManager?.canRedo ?? false)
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

        // La barre ne peut pas montrer plus de sept boutons : au-delà, iOS range les derniers dans un menu « … ». Annuler et
        // rétablir n'y sont pas : ils sont en haut de l'écran pendant la saisie, comme dans Notes (D134).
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

        // L'image et le tableau ont chacun leur bouton, sans menu entre les deux.
        let image = item("photo", String(localized: "Ajouter une photo ou une vidéo", bundle: .module), "toolbar.image", #selector(imageTapped))
        let table = item("tablecells", String(localized: "Tableau", bundle: .module), "toolbar.table", #selector(tableTapped))

        toolbar.items = [
            format,
            item("checklist", String(localized: "Liste à cocher", bundle: .module), "toolbar.checkbox", #selector(checkboxTapped)),
            lists,
            image,
            table,
            item(
                "keyboard.chevron.compact.down",
                String(localized: "Fermer le clavier", bundle: .module),
                "toolbar.dismiss",
                #selector(dismissTapped)
            ),
        ]
        return toolbar
    }

    /// Le menu « Aa » : le genre du paragraphe, puis la mise en forme du texte, l'alignement et la couleur.
    /// Une coche montre ce que la sélection a déjà.
    func formatMenuItems() -> [UIMenuElement] {
        let kind = kindAtSelection()

        func block(_ title: String, _ symbol: String, _ target: NoteBlock.Kind) -> UIAction {
            UIAction(title: title, image: UIImage(systemName: symbol), state: kind == target ? .on : .off) { [weak self] _ in
                if target == .paragraph { self?.setKind(.paragraph) } else { self?.toggle(target) }
            }
        }

        // Le menu s'ouvre vers le haut, depuis la barre du clavier : iOS montre alors le premier élément en bas. On donne les
        // éléments à l'envers pour qu'il se lise de haut en bas comme le panneau de Notes, « Titre » en tête (D134).
        let blocks: [UIMenuElement] = [
            block(String(localized: "Titre", bundle: .module), "textformat.size.larger", .title),
            block(String(localized: "Sous-titre", bundle: .module), "textformat.size", .heading),
            block(String(localized: "Titre secondaire", bundle: .module), "textformat.size.smaller", .subheading),
            block(String(localized: "Texte", bundle: .module), "textformat", .paragraph),
            block(String(localized: "Bloc de texte", bundle: .module), "chevron.left.forwardslash.chevron.right", .monospaced),
            block(String(localized: "Citation", bundle: .module), "text.quote", .quote),
        ]
        let sections: [UIMenuElement] = [
            UIMenu(options: .displayInline, children: blocks.reversed()),
            UIMenu(options: [.displayInline, .displayAsPalette], children: styleActions()),
            UIMenu(options: [.displayInline, .displayAsPalette], children: alignmentActions()),
            UIMenu(options: .displayInline, children: [
                FormatMenu.colorMenu(
                    current: currentTextColor(),
                    setColor: { [weak self] in self?.setTextColor($0) },
                    pickCustom: { [weak self] in self?.pickCustomColor() }
                )
            ]),
        ]
        return sections.reversed()
    }

    /// Gras, italique, souligné, barré, puis le choix de la couleur. Sert au menu « Aa » et au menu d'une sélection.
    func inlineMenuElements() -> [UIMenuElement] {
        FormatMenu.elements(
            style: currentInlineStyle(),
            color: currentTextColor(),
            toggle: { [weak self] in self?.toggleInline($0) },
            setColor: { [weak self] in self?.setTextColor($0) },
            pickCustom: { [weak self] in self?.pickCustomColor() }
        )
    }

    /// Ouvre le sélecteur de couleurs du système, puis colore la sélection (ou la saisie à venir) de la couleur choisie.
    func pickCustomColor() {
        CustomColorPicker.present(
            from: textView,
            initial: currentTextColor(),
            apply: { [weak self] in self?.setTextColor($0) },
            restoreFocus: { [weak self] in self?.textView.becomeFirstResponder() }
        )
    }

    private func styleActions() -> [UIAction] {
        FormatMenu.styleActions(style: currentInlineStyle()) { [weak self] in self?.toggleInline($0) }
    }

    /// Les quatre alignements, d'une seule ligne d'icônes dans le menu « Aa ».
    private func alignmentActions() -> [UIAction] {
        let current = currentAlignment()
        func item(_ title: String, _ symbol: String, _ value: NoteBlock.Alignment) -> UIAction {
            UIAction(title: title, image: UIImage(systemName: symbol), state: current == value ? .on : .off) {
                [weak self] _ in self?.setAlignment(value)
            }
        }
        return [
            item(String(localized: "À gauche", bundle: .module), "text.alignleft", .leading),
            item(String(localized: "Centré", bundle: .module), "text.aligncenter", .center),
            item(String(localized: "À droite", bundle: .module), "text.alignright", .trailing),
            item(String(localized: "Justifié", bundle: .module), "text.justify", .justified),
        ]
    }

    @objc func checkboxTapped() { toggle(.checkbox) }
    @objc func imageTapped() { onRequestImage?() }
    @objc func tableTapped() { insertTable() }
    @objc func dismissTapped() { textView.resignFirstResponder() }

    // MARK: - Cases à cocher

    @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
        let point = recognizer.location(in: textView)
        toggleCheckboxIfTapped(at: point)
        openImageIfTapped(at: point)
        openNoteLinkIfTapped(at: point)
    }

    /// Un toucher sur une image l'ouvre en grand.
    private func openImageIfTapped(at point: CGPoint) {
        let storage = textView.textStorage
        let nsString = storage.string as NSString
        guard nsString.length > 0, let position = textView.closestPosition(to: point) else { return }
        let offset = textView.offset(from: textView.beginningOfDocument, to: position)
        let paragraph = nsString.paragraphRange(for: NSRange(location: min(offset, nsString.length - 1), length: 0))
        guard paragraph.length > 0,
            let image = storage.attribute(.attachment, at: paragraph.location, effectiveRange: nil) as? ImageAttachment,
            let start = textView.position(from: textView.beginningOfDocument, offset: paragraph.location),
            let end = textView.position(from: start, offset: 1),
            let range = textView.textRange(from: start, to: end),
            textView.firstRect(for: range).insetBy(dx: -4, dy: -4).contains(point)
        else { return }
        onOpenAttachment?(NoteBlock(kind: .image, attachmentId: image.attachmentId))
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
