import MinglezyCore
import UIKit

/// Un tableau, inséré comme un caractère seul dans son propre paragraphe. Ses cellules se modifient sur place :
/// les ajouts et suppressions de lignes ou de colonnes passent par le moteur, qui remplace la pièce jointe.
final class TableAttachment: NSTextAttachment {
    var cells: [[String]]
    /// La mise en forme du texte de chaque cellule, de la même forme que `cells`.
    var cellSpans: [[[NoteBlock.Span]]]
    /// Appelé quand une cellule change : le moteur prévient l'écran pour que la note soit enregistrée.
    var onCellsChange: (() -> Void)?
    /// Appelé quand une ligne change de hauteur parce qu'une cellule a gagné ou perdu une ligne de texte.
    var onHeightChange: (() -> Void)?
    /// Appelé pour une action sur la structure : ajouter ou retirer une ligne ou une colonne, supprimer le tableau.
    var onAction: ((TableAction) -> Void)?
    /// Vrai pour une note qu'on peut lire sans la modifier (partage en lecture seule, décision D113) : les cellules ne se saisissent pas.
    var isReadOnly = false

    init(cells: [[String]], spans: [[[NoteBlock.Span]]] = []) {
        // Chaque rangée a autant de cellules que la plus longue.
        let source = cells.isEmpty ? NoteBlock.table().cells : cells
        let columns = source.map(\.count).max() ?? 1
        let rectangular = source.map { $0 + Array(repeating: "", count: columns - $0.count) }
        self.cells = rectangular
        cellSpans = Self.shaped(spans, like: rectangular)
        super.init(data: nil, ofType: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    /// Les mises en forme rangées comme les cellules, avec une liste vide pour celles qui n'en ont pas.
    static func shaped(_ spans: [[[NoteBlock.Span]]], like cells: [[String]]) -> [[[NoteBlock.Span]]] {
        cells.enumerated().map { rowIndex, row in
            row.indices.map { column in
                spans.indices.contains(rowIndex) && spans[rowIndex].indices.contains(column) ? spans[rowIndex][column] : []
            }
        }
    }

    override func viewProvider(
        for parentView: UIView?,
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> NSTextAttachmentViewProvider? {
        TableViewProvider(
            textAttachment: self,
            parentView: parentView,
            textLayoutManager: textContainer?.textLayoutManager,
            location: location
        )
    }

    var rowCount: Int { cells.count }
    var columnCount: Int { cells.map(\.count).max() ?? 1 }
}

/// Ce qu'on peut faire à un tableau depuis son menu.
enum TableAction {
    case addRow(after: Int)
    case addColumn(after: Int)
    case deleteRow(Int)
    case deleteColumn(Int)
    case deleteTable
}

/// Les mesures d'un tableau. Une cellule peut tenir sur plusieurs lignes : la hauteur d'une rangée est celle de sa cellule
/// la plus haute, et le tableau entier mesure ces hauteurs plus la barre d'actions.
enum TableMetrics {
    static let toolbarHeight: CGFloat = 36
    static let minimumColumnWidth: CGFloat = 112
    static let cellInsets = UIEdgeInsets(top: 12, left: 8, bottom: 12, right: 8)

    static var minimumRowHeight: CGFloat {
        max(44, ceil(BlockStyle.bodyFont.lineHeight) + cellInsets.top + cellInsets.bottom)
    }

    static func columnWidth(columns: Int, available: CGFloat) -> CGFloat {
        max(minimumColumnWidth, floor(available / CGFloat(max(1, columns))))
    }

    /// La hauteur de chaque rangée pour une largeur disponible.
    static func rowHeights(for table: TableAttachment, available: CGFloat) -> [CGFloat] {
        let width = columnWidth(columns: table.columnCount, available: available) - cellInsets.left - cellInsets.right
        return table.cells.enumerated().map { rowIndex, row in
            var tallest = minimumRowHeight
            for (column, text) in row.enumerated() where !text.isEmpty {
                let content = attributedText(text, spans: table.cellSpans[rowIndex][column], header: rowIndex == 0)
                let box = content.boundingRect(
                    with: CGSize(width: max(1, width), height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    context: nil
                )
                tallest = max(tallest, ceil(box.height) + cellInsets.top + cellInsets.bottom + 1)
            }
            return tallest
        }
    }

    static func height(of rows: [CGFloat]) -> CGFloat {
        toolbarHeight + rows.reduce(0, +)
    }

    /// La police d'une cellule : celle du corps, en gras dans la première rangée (l'en-tête).
    static func font(style: NoteBlock.Style, header: Bool) -> UIFont {
        BlockStyle.font(for: .paragraph, style: header ? style.union(.bold) : style)
    }

    /// Le texte d'une cellule avec sa mise en forme.
    static func attributedText(_ text: String, spans: [NoteBlock.Span], header: Bool) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text)
        for span in NoteBlock.cleaned(spans, textLength: (text as NSString).length) {
            let range = NSRange(location: span.location, length: span.length)
            if !span.style.isEmpty { result.addAttribute(.inlineStyle, value: span.style.rawValue, range: range) }
            if let color = span.color { result.addAttribute(.inlineColor, value: color.rawValue, range: range) }
        }
        restyle(result, header: header)
        return result
    }

    /// Donne à tout le texte d'une cellule la police, le soulignement, le barré et la couleur que demandent ses attributs
    /// `inlineStyle` et `inlineColor`. Les liens sont repérés au passage.
    static func restyle(_ text: NSMutableAttributedString, header: Bool) {
        let all = NSRange(location: 0, length: text.length)
        text.addAttributes([.font: font(style: [], header: header), .foregroundColor: UIColor.label], range: all)
        text.removeAttribute(.underlineStyle, range: all)
        text.removeAttribute(.strikethroughStyle, range: all)
        text.removeAttribute(.link, range: all)
        var runs: [(NSRange, InlineFormat)] = []
        text.enumerateAttributes(in: all) { attributes, run, _ in
            let format = InlineFormat(attributes: attributes)
            if !format.isPlain { runs.append((run, format)) }
        }
        for (run, format) in runs {
            text.addAttribute(.font, value: font(style: format.style, header: header), range: run)
            if format.style.contains(.underline) { text.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: run) }
            if format.style.contains(.strikethrough) { text.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: run) }
            if let color = format.color { text.addAttribute(.foregroundColor, value: BlockStyle.uiColor(for: color), range: run) }
        }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            detector.enumerateMatches(in: text.string, options: [], range: all) { match, _, _ in
                if let match, let url = match.url { text.addAttribute(.link, value: url, range: match.range) }
            }
        }
    }

    /// Les mises en forme d'un texte de cellule, relues depuis ses attributs.
    static func spans(of text: NSAttributedString) -> [NoteBlock.Span] {
        var spans: [NoteBlock.Span] = []
        text.enumerateAttributes(in: NSRange(location: 0, length: text.length)) { attributes, run, _ in
            let format = InlineFormat(attributes: attributes)
            if !format.isPlain {
                spans.append(NoteBlock.Span(location: run.location, length: run.length, style: format.style, color: format.color))
            }
        }
        return NoteBlock.cleaned(spans, textLength: text.length)
    }
}

final class TableViewProvider: NSTextAttachmentViewProvider {
    override init(
        textAttachment: NSTextAttachment,
        parentView: UIView?,
        textLayoutManager: NSTextLayoutManager?,
        location: any NSTextLocation
    ) {
        super.init(textAttachment: textAttachment, parentView: parentView, textLayoutManager: textLayoutManager, location: location)
        tracksTextAttachmentViewBounds = true
    }

    override func loadView() {
        // TextKit demande la vue sur le fil principal, mais sans le dire à Swift.
        guard let table = textAttachment as? TableAttachment else { return }
        nonisolated(unsafe) let unsafeTable = table
        let grid = MainActor.assumeIsolated { TableGridView(table: unsafeTable) }
        view = grid
    }

    override func attachmentBounds(
        for attributes: [NSAttributedString.Key: Any],
        location: any NSTextLocation,
        textContainer: NSTextContainer?,
        proposedLineFragment: CGRect,
        position: CGPoint
    ) -> CGRect {
        guard let table = textAttachment as? TableAttachment else { return .zero }
        let width = max(proposedLineFragment.width, 1)
        // TextKit demande les dimensions sur le fil principal, mais sans le dire à Swift.
        nonisolated(unsafe) let unsafeTable = table
        let height = MainActor.assumeIsolated { TableMetrics.height(of: TableMetrics.rowHeights(for: unsafeTable, available: width)) }
        return CGRect(x: 0, y: 0, width: width, height: height)
    }
}

/// Une cellule de tableau : un petit éditeur de texte sur plusieurs lignes, avec les raccourcis de mise en forme.
final class TableCellTextView: UITextView {
    var onStyleShortcut: ((NoteBlock.Style) -> Void)?
    var onTab: ((_ backward: Bool) -> Void)?

    override var keyCommands: [UIKeyCommand]? {
        func command(_ title: String?, _ input: String, _ flags: UIKeyModifierFlags, _ action: Selector) -> UIKeyCommand {
            let command = UIKeyCommand(title: title ?? "", action: action, input: input, modifierFlags: flags)
            command.wantsPriorityOverSystemBehavior = true
            return command
        }
        return (super.keyCommands ?? []) + [
            command(String(localized: "Barré", bundle: .module), "x", [.command, .shift], #selector(strikethroughShortcut)),
            command(nil, "\t", [], #selector(nextCell)),
            command(nil, "\t", .shift, #selector(previousCell)),
        ]
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(toggleBoldface(_:)) || action == #selector(toggleItalics(_:)) || action == #selector(toggleUnderline(_:)) {
            return true
        }
        return super.canPerformAction(action, withSender: sender)
    }

    override func toggleBoldface(_ sender: Any?) { onStyleShortcut?(.bold) }
    override func toggleItalics(_ sender: Any?) { onStyleShortcut?(.italic) }
    override func toggleUnderline(_ sender: Any?) { onStyleShortcut?(.underline) }
    @objc private func strikethroughShortcut() { onStyleShortcut?(.strikethrough) }
    @objc private func nextCell() { onTab?(false) }
    @objc private func previousCell() { onTab?(true) }
}

/// La grille d'un tableau : une barre d'actions, puis des cellules de texte. Une grille plus large que l'écran
/// se fait défiler de côté.
final class TableGridView: UIView, UITextViewDelegate {
    private let table: TableAttachment
    private let scrollView = UIScrollView()
    private let menuButton = UIButton(type: .system)
    private var cellViews: [[TableCellTextView]] = []
    private var focusedCell: (row: Int, column: Int)?
    private var laidOutHeights: [CGFloat] = []
    private lazy var accessory = makeAccessory()
    /// La mise en forme choisie sans sélection : elle s'applique à ce qu'on tape, jusqu'à ce que le curseur bouge.
    private var pendingFormat: InlineFormat?
    private var insertion: NSRange?
    private var justTyped = false

    init(table: TableAttachment) {
        self.table = table
        super.init(frame: .zero)
        backgroundColor = .clear
        accessibilityIdentifier = "note.table"

        scrollView.showsHorizontalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = false
        scrollView.keyboardDismissMode = .none
        addSubview(scrollView)

        var configuration = UIButton.Configuration.plain()
        configuration.image = UIImage(systemName: "ellipsis.circle")
        menuButton.configuration = configuration
        menuButton.accessibilityLabel = String(localized: "Actions du tableau", bundle: .module)
        menuButton.accessibilityIdentifier = "table.menu"
        menuButton.showsMenuAsPrimaryAction = true
        menuButton.menu = UIMenu(children: [
            UIDeferredMenuElement.uncached { [weak self] completion in completion(self?.menuItems() ?? []) }
        ])
        menuButton.isHidden = table.isReadOnly
        addSubview(menuButton)

        buildCells()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    private func buildCells() {
        let columns = table.columnCount
        for (rowIndex, row) in table.cells.enumerated() {
            var line: [TableCellTextView] = []
            for column in 0..<columns {
                let view = TableCellTextView()
                let text = column < row.count ? row[column] : ""
                view.attributedText = TableMetrics.attributedText(text, spans: table.cellSpans[rowIndex][column], header: rowIndex == 0)
                if text.isEmpty {
                    view.typingAttributes = [
                        .font: TableMetrics.font(style: [], header: rowIndex == 0),
                        .foregroundColor: UIColor.label,
                    ]
                }
                view.isScrollEnabled = false
                view.isEditable = !table.isReadOnly
                view.textContainerInset = TableMetrics.cellInsets
                view.textContainer.lineFragmentPadding = 0
                view.adjustsFontForContentSizeCategory = true
                view.backgroundColor = rowIndex == 0 ? .secondarySystemBackground : .clear
                view.delegate = self
                view.tag = rowIndex * 1000 + column
                view.layer.borderWidth = 0.5
                view.layer.borderColor = UIColor.separator.cgColor
                view.inputAccessoryView = accessory
                view.allowsEditingTextAttributes = false
                view.accessibilityLabel = String(
                    format: String(localized: "Ligne %lld, colonne %lld", bundle: .module),
                    rowIndex + 1,
                    column + 1
                )
                view.accessibilityIdentifier = "table.cell.\(rowIndex).\(column)"
                view.onStyleShortcut = { [weak self, weak view] style in
                    guard let self, let view else { return }
                    self.toggle(style, in: view)
                }
                view.onTab = { [weak self, weak view] backward in
                    guard let self, let view else { return }
                    self.moveFocus(from: view, backward: backward)
                }
                scrollView.addSubview(view)
                line.append(view)
            }
            cellViews.append(line)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let columns = max(1, table.columnCount)
        let columnWidth = TableMetrics.columnWidth(columns: columns, available: bounds.width)
        let heights = TableMetrics.rowHeights(for: table, available: bounds.width)
        laidOutHeights = heights
        menuButton.frame = CGRect(x: bounds.width - 44, y: 0, width: 44, height: TableMetrics.toolbarHeight)
        scrollView.frame = CGRect(x: 0, y: TableMetrics.toolbarHeight, width: bounds.width, height: max(0, bounds.height - TableMetrics.toolbarHeight))
        scrollView.contentSize = CGSize(width: columnWidth * CGFloat(columns), height: heights.reduce(0, +))
        var top: CGFloat = 0
        for (rowIndex, line) in cellViews.enumerated() {
            for (column, view) in line.enumerated() {
                view.frame = CGRect(x: CGFloat(column) * columnWidth, y: top, width: columnWidth, height: heights[rowIndex])
            }
            top += heights[rowIndex]
        }
    }

    // MARK: - Saisie

    private func position(of view: UITextView) -> (row: Int, column: Int) {
        (view.tag / 1000, view.tag % 1000)
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
        focusedCell = position(of: textView)
        pendingFormat = nil
    }

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        insertion = pendingFormat != nil && !text.isEmpty ? NSRange(location: range.location, length: (text as NSString).length) : nil
        return true
    }

    func textViewDidChangeSelection(_ textView: UITextView) {
        // Le curseur avance de lui-même quand on tape : seul un vrai déplacement annule le style choisi.
        if justTyped { justTyped = false } else { pendingFormat = nil }
    }

    func textViewDidChange(_ textView: UITextView) {
        guard textView.markedTextRange == nil else { return }
        let (row, column) = position(of: textView)
        guard row < table.cells.count, column < table.cells[row].count else { return }
        let selection = textView.selectedRange
        if let range = insertion, let format = pendingFormat, NSMaxRange(range) <= textView.textStorage.length {
            apply(format, to: range, in: textView)
            justTyped = true
        }
        insertion = nil
        TableMetrics.restyle(textView.textStorage, header: row == 0)
        textView.selectedRange = selection
        table.cells[row][column] = textView.text ?? ""
        table.cellSpans[row][column] = TableMetrics.spans(of: textView.textStorage)
        table.onCellsChange?()
        refreshHeights()
    }

    /// Une cellule qui gagne ou perd une ligne change la hauteur de sa rangée, donc celle du tableau dans la note.
    private func refreshHeights() {
        let heights = TableMetrics.rowHeights(for: table, available: bounds.width)
        guard heights != laidOutHeights else { return }
        setNeedsLayout()
        layoutIfNeeded()
        table.onHeightChange?()
    }

    private func moveFocus(from view: UITextView, backward: Bool) {
        let (row, column) = position(of: view)
        let columns = table.columnCount
        var index = row * columns + column + (backward ? -1 : 1)
        index = max(0, min(index, table.rowCount * columns - 1))
        cellViews[index / columns][index % columns].becomeFirstResponder()
    }

    // MARK: - Mise en forme d'une cellule

    private var focusedView: TableCellTextView? {
        focusedCell.flatMap { cell in
            cellViews.indices.contains(cell.row) && cellViews[cell.row].indices.contains(cell.column) ? cellViews[cell.row][cell.column] : nil
        }
    }

    private func apply(_ format: InlineFormat, to range: NSRange, in view: UITextView) {
        let storage = view.textStorage
        if format.style.isEmpty {
            storage.removeAttribute(.inlineStyle, range: range)
        } else {
            storage.addAttribute(.inlineStyle, value: format.style.rawValue, range: range)
        }
        if let color = format.color {
            storage.addAttribute(.inlineColor, value: color.rawValue, range: range)
        } else {
            storage.removeAttribute(.inlineColor, range: range)
        }
    }

    /// La mise en forme du caractère juste avant le curseur, ou aucune.
    private func caretFormat(of view: UITextView) -> InlineFormat {
        let location = view.selectedRange.location
        guard location > 0, location <= view.textStorage.length else { return InlineFormat() }
        return InlineFormat(attributes: view.textStorage.attributes(at: location - 1, effectiveRange: nil))
    }

    /// La mise en forme commune au texte sélectionné, ou à la saisie à venir quand rien n'est sélectionné.
    private func format(of view: UITextView) -> InlineFormat {
        let selection = view.selectedRange
        guard selection.length > 0 else { return pendingFormat ?? caretFormat(of: view) }
        var common: InlineFormat?
        view.textStorage.enumerateAttributes(in: selection) { attributes, _, _ in
            let format = InlineFormat(attributes: attributes)
            guard var current = common else {
                common = format
                return
            }
            current.style.formIntersection(format.style)
            if current.color != format.color { current.color = nil }
            common = current
        }
        return common ?? InlineFormat()
    }

    private func toggle(_ style: NoteBlock.Style, in view: UITextView) {
        let current = format(of: view)
        let removing = current.style.contains(style)
        change(view) { format in
            if removing { format.style.remove(style) } else { format.style.insert(style) }
        }
    }

    private func setColor(_ color: NoteBlock.TextColor?, in view: UITextView) {
        change(view) { $0.color = color }
    }

    private func change(_ view: UITextView, _ transform: (inout InlineFormat) -> Void) {
        let selection = view.selectedRange
        if selection.length == 0 {
            var format = pendingFormat ?? caretFormat(of: view)
            transform(&format)
            pendingFormat = format
            var attributes = view.typingAttributes
            attributes[.inlineStyle] = format.style.rawValue
            attributes[.inlineColor] = format.color?.rawValue ?? ""
            let (row, _) = position(of: view)
            attributes[.font] = TableMetrics.font(style: format.style, header: row == 0)
            attributes[.underlineStyle] = format.style.contains(.underline) ? NSUnderlineStyle.single.rawValue : 0
            attributes[.strikethroughStyle] = format.style.contains(.strikethrough) ? NSUnderlineStyle.single.rawValue : 0
            attributes[.foregroundColor] = format.color.map(BlockStyle.uiColor(for:)) ?? UIColor.label
            view.typingAttributes = attributes
            return
        }
        var changes: [(NSRange, InlineFormat)] = []
        view.textStorage.enumerateAttributes(in: selection) { attributes, run, _ in
            var format = InlineFormat(attributes: attributes)
            transform(&format)
            changes.append((run, format))
        }
        for (run, format) in changes {
            if format.style.isEmpty {
                view.textStorage.removeAttribute(.inlineStyle, range: run)
            } else {
                view.textStorage.addAttribute(.inlineStyle, value: format.style.rawValue, range: run)
            }
            if let color = format.color {
                view.textStorage.addAttribute(.inlineColor, value: color.rawValue, range: run)
            } else {
                view.textStorage.removeAttribute(.inlineColor, range: run)
            }
        }
        textViewDidChange(view)
    }

    /// La barre au-dessus du clavier d'une cellule : mise en forme, puis fermeture du clavier.
    private func makeAccessory() -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
        toolbar.autoresizingMask = .flexibleWidth

        func button(_ symbol: String, _ label: String, _ identifier: String, _ style: NoteBlock.Style) -> UIBarButtonItem {
            let item = UIBarButtonItem(
                image: UIImage(systemName: symbol),
                primaryAction: UIAction { [weak self] _ in
                    guard let self, let view = self.focusedView else { return }
                    self.toggle(style, in: view)
                }
            )
            item.accessibilityLabel = label
            item.accessibilityIdentifier = identifier
            return item
        }
        let colors = UIBarButtonItem(
            image: UIImage(systemName: "paintpalette"),
            menu: UIMenu(children: [
                UIDeferredMenuElement.uncached { [weak self] completion in
                    guard let self, let view = self.focusedView else { return completion([]) }
                    // Le bouton est déjà celui de la couleur : on montre directement les teintes.
                    completion(
                        FormatMenu.colorMenu(
                            current: self.format(of: view).color,
                            setColor: { [weak self, weak view] color in
                                guard let self, let view else { return }
                                self.setColor(color, in: view)
                            },
                            pickCustom: { [weak self, weak view] in
                                guard let self, let view else { return }
                                CustomColorPicker.present(
                                    from: view,
                                    initial: self.format(of: view).color,
                                    apply: { [weak self, weak view] color in
                                        guard let self, let view else { return }
                                        self.setColor(color, in: view)
                                    },
                                    restoreFocus: { [weak view] in view?.becomeFirstResponder() }
                                )
                            }
                        ).children
                    )
                }
            ])
        )
        colors.accessibilityLabel = String(localized: "Couleur", bundle: .module)
        colors.accessibilityIdentifier = "table.cell.color"
        let dismiss = UIBarButtonItem(
            image: UIImage(systemName: "keyboard.chevron.compact.down"),
            primaryAction: UIAction { [weak self] _ in self?.focusedView?.resignFirstResponder() }
        )
        dismiss.accessibilityLabel = String(localized: "Fermer le clavier", bundle: .module)
        dismiss.accessibilityIdentifier = "table.cell.dismiss"
        toolbar.items = [
            button("bold", String(localized: "Gras", bundle: .module), "table.cell.bold", .bold),
            button("italic", String(localized: "Italique", bundle: .module), "table.cell.italic", .italic),
            button("underline", String(localized: "Souligné", bundle: .module), "table.cell.underline", .underline),
            button("strikethrough", String(localized: "Barré", bundle: .module), "table.cell.strikethrough", .strikethrough),
            colors,
            UIBarButtonItem(systemItem: .flexibleSpace),
            dismiss,
        ]
        return toolbar
    }

    // MARK: - Menu du tableau

    private func menuItems() -> [UIMenuElement] {
        let row = focusedCell?.row ?? table.rowCount - 1
        let column = focusedCell?.column ?? table.columnCount - 1
        let add = UIMenu(options: .displayInline, children: [
            UIAction(title: String(localized: "Ajouter une ligne", bundle: .module), image: UIImage(systemName: "rectangle.split.1x2")) {
                [weak table] _ in table?.onAction?(.addRow(after: row))
            },
            UIAction(title: String(localized: "Ajouter une colonne", bundle: .module), image: UIImage(systemName: "rectangle.split.2x1")) {
                [weak table] _ in table?.onAction?(.addColumn(after: column))
            },
        ])
        let removeRow = UIAction(
            title: String(localized: "Supprimer la ligne", bundle: .module),
            image: UIImage(systemName: "minus.rectangle"),
            attributes: table.rowCount > 1 ? [.destructive] : [.disabled, .destructive]
        ) { [weak table] _ in table?.onAction?(.deleteRow(row)) }
        let removeColumn = UIAction(
            title: String(localized: "Supprimer la colonne", bundle: .module),
            image: UIImage(systemName: "minus.rectangle.portrait"),
            attributes: table.columnCount > 1 ? [.destructive] : [.disabled, .destructive]
        ) { [weak table] _ in table?.onAction?(.deleteColumn(column)) }
        let removeTable = UIAction(
            title: String(localized: "Supprimer le tableau", bundle: .module),
            image: UIImage(systemName: "trash"),
            attributes: .destructive
        ) { [weak table] _ in table?.onAction?(.deleteTable) }
        return [add, UIMenu(options: .displayInline, children: [removeRow, removeColumn, removeTable])]
    }
}
