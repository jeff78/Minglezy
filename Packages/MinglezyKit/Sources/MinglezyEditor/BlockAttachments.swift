import MinglezyCore
import UIKit

/// Puce, numéro ou case à cocher, placé comme premier caractère d'un paragraphe de liste.
///
/// Le lien avec une tâche (`taskId`) vit ici et non dans les attributs du texte : une nouvelle ligne, créée avec
/// Entrée, reçoit une pièce jointe neuve et ne copie donc jamais le lien.
final class MarkerAttachment: NSTextAttachment {
    let kind: NoteBlock.Kind
    let isChecked: Bool
    let taskId: UUID?
    /// Le numéro affiché, pour une liste numérotée. Il se déduit de la place dans la liste et n'est jamais enregistré.
    let number: Int

    init(kind: NoteBlock.Kind, isChecked: Bool, taskId: UUID? = nil, number: Int = 1) {
        self.kind = kind
        self.isChecked = isChecked
        self.taskId = kind == .checkbox ? taskId : nil
        self.number = kind == .numbered ? number : 0
        super.init(data: nil, ofType: nil)

        let font = BlockStyle.bodyFont
        let width = BlockStyle.markerWidth
        let side = ceil(font.pointSize * 1.2)
        image = Self.renderImage(kind: kind, isChecked: isChecked, number: number, font: font, size: CGSize(width: width, height: side))
        bounds = CGRect(x: 0, y: (font.capHeight - side) / 2, width: width, height: side)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    /// Image en mode modèle : elle prend la couleur du texte du paragraphe.
    private static func renderImage(kind: NoteBlock.Kind, isChecked: Bool, number: Int, font: UIFont, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { _ in
            UIColor.black.setFill()
            if kind == .checkbox {
                let name = isChecked ? "checkmark.circle.fill" : "circle"
                let configuration = UIImage.SymbolConfiguration(pointSize: font.pointSize * 1.1, weight: .regular)
                let symbol = UIImage(systemName: name, withConfiguration: configuration)?
                    .withTintColor(.black, renderingMode: .alwaysOriginal)
                symbol?.draw(
                    in: CGRect(
                        x: 0,
                        y: (size.height - (symbol?.size.height ?? 0)) / 2,
                        width: symbol?.size.width ?? 0,
                        height: symbol?.size.height ?? 0
                    )
                )
            } else if kind == .numbered {
                let label = "\(number)." as NSString
                let numberFont = UIFont.monospacedDigitSystemFont(ofSize: font.pointSize, weight: .regular)
                let attributes: [NSAttributedString.Key: Any] = [.font: numberFont, .foregroundColor: UIColor.black]
                let textSize = label.size(withAttributes: attributes)
                // Les numéros sont alignés à droite, contre le texte, comme dans toute liste numérotée.
                label.draw(at: CGPoint(x: max(0, size.width - textSize.width - font.pointSize * 0.35), y: (size.height - textSize.height) / 2), withAttributes: attributes)
            } else {
                let diameter = font.pointSize * 0.36
                UIBezierPath(
                    ovalIn: CGRect(x: 4, y: (size.height - diameter) / 2, width: diameter, height: diameter)
                ).fill()
            }
        }
        return image.withRenderingMode(.alwaysTemplate)
    }
}

/// Image d'une note, insérée comme un caractère seul dans son propre paragraphe.
final class ImageAttachment: NSTextAttachment {
    let attachmentId: UUID

    init(id: UUID, image: UIImage?) {
        attachmentId = id
        super.init(data: nil, ofType: nil)
        self.image = image ?? UIImage(systemName: "photo")
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    /// L'image prend la largeur de la ligne, sans jamais être agrandie.
    override func attachmentBounds(
        for attributes: [NSAttributedString.Key: Any],
        location: any NSTextLocation,
        textContainer: NSTextContainer?,
        proposedLineFragment: CGRect,
        position: CGPoint
    ) -> CGRect {
        guard let size = image?.size, size.width > 0, size.height > 0 else {
            return CGRect(x: 0, y: 0, width: 44, height: 44)
        }
        let available = max(proposedLineFragment.width, 44)
        let scale = min(1, available / size.width)
        return CGRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
    }
}

/// Un tableau, inséré comme un caractère seul dans son propre paragraphe. Ses cellules se modifient sur place :
/// les ajouts et suppressions de lignes ou de colonnes passent par le moteur, qui remplace la pièce jointe.
final class TableAttachment: NSTextAttachment {
    var cells: [[String]]
    /// Appelé quand une cellule change : le moteur prévient l'écran pour que la note soit enregistrée.
    var onCellsChange: (() -> Void)?
    /// Appelé pour une action sur la structure : ajouter ou retirer une ligne ou une colonne, supprimer le tableau.
    var onAction: ((TableAction) -> Void)?

    init(cells: [[String]]) {
        self.cells = cells.isEmpty ? NoteBlock.table().cells : cells
        super.init(data: nil, ofType: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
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

enum TableMetrics {
    static let toolbarHeight: CGFloat = 36
    static let minimumColumnWidth: CGFloat = 112

    static var rowHeight: CGFloat {
        max(44, ceil(BlockStyle.bodyFont.lineHeight) + 24)
    }

    static func height(rows: Int) -> CGFloat {
        toolbarHeight + CGFloat(rows) * rowHeight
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
        let rows = (textAttachment as? TableAttachment)?.rowCount ?? 1
        return CGRect(x: 0, y: 0, width: max(proposedLineFragment.width, 1), height: TableMetrics.height(rows: rows))
    }
}

/// La grille d'un tableau : une barre d'actions, puis des cellules de texte sur une seule ligne. Une grille plus large
/// que l'écran se fait défiler de côté.
final class TableGridView: UIView, UITextFieldDelegate {
    private let table: TableAttachment
    private let scrollView = UIScrollView()
    private let menuButton = UIButton(type: .system)
    private var fields: [[UITextField]] = []
    private var focusedCell: (row: Int, column: Int)?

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
        addSubview(menuButton)

        buildFields()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    private func buildFields() {
        let columns = table.columnCount
        for (rowIndex, row) in table.cells.enumerated() {
            var line: [UITextField] = []
            for column in 0..<columns {
                let field = UITextField()
                field.text = column < row.count ? row[column] : ""
                field.font = rowIndex == 0 ? UIFont.preferredFont(forTextStyle: .body).withBoldTrait() : BlockStyle.bodyFont
                field.adjustsFontForContentSizeCategory = true
                field.textColor = .label
                field.backgroundColor = rowIndex == 0 ? .secondarySystemBackground : .clear
                field.returnKeyType = .next
                field.autocorrectionType = .default
                field.delegate = self
                field.tag = rowIndex * 1000 + column
                field.layer.borderWidth = 0.5
                field.layer.borderColor = UIColor.separator.cgColor
                field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 8, height: 1))
                field.leftViewMode = .always
                field.accessibilityLabel = String(
                    format: String(localized: "Ligne %lld, colonne %lld", bundle: .module),
                    rowIndex + 1,
                    column + 1
                )
                field.accessibilityIdentifier = "table.cell.\(rowIndex).\(column)"
                field.addTarget(self, action: #selector(cellChanged(_:)), for: .editingChanged)
                scrollView.addSubview(field)
                line.append(field)
            }
            fields.append(line)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let columns = max(1, table.columnCount)
        let columnWidth = max(TableMetrics.minimumColumnWidth, floor(bounds.width / CGFloat(columns)))
        let rowHeight = TableMetrics.rowHeight
        menuButton.frame = CGRect(x: bounds.width - 44, y: 0, width: 44, height: TableMetrics.toolbarHeight)
        scrollView.frame = CGRect(x: 0, y: TableMetrics.toolbarHeight, width: bounds.width, height: bounds.height - TableMetrics.toolbarHeight)
        scrollView.contentSize = CGSize(width: columnWidth * CGFloat(columns), height: rowHeight * CGFloat(fields.count))
        for (rowIndex, line) in fields.enumerated() {
            for (column, field) in line.enumerated() {
                field.frame = CGRect(x: CGFloat(column) * columnWidth, y: CGFloat(rowIndex) * rowHeight, width: columnWidth, height: rowHeight)
            }
        }
    }

    @objc private func cellChanged(_ field: UITextField) {
        let (row, column) = (field.tag / 1000, field.tag % 1000)
        guard row < table.cells.count else { return }
        while table.cells[row].count <= column { table.cells[row].append("") }
        table.cells[row][column] = field.text ?? ""
        table.onCellsChange?()
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
        focusedCell = (textField.tag / 1000, textField.tag % 1000)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let (row, column) = (textField.tag / 1000, textField.tag % 1000)
        // Entrée passe à la cellule suivante, puis à la première de la ligne d'après, et ferme le clavier à la fin.
        if column + 1 < fields[row].count {
            fields[row][column + 1].becomeFirstResponder()
        } else if row + 1 < fields.count {
            fields[row + 1][0].becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
        }
        return false
    }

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

private extension UIFont {
    func withBoldTrait() -> UIFont {
        guard let descriptor = fontDescriptor.withSymbolicTraits(.traitBold) else { return self }
        return UIFont(descriptor: descriptor, size: 0)
    }
}
