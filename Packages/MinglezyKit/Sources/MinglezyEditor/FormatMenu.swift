import MinglezyCore
import UIKit

/// Les entrées de menu de mise en forme du texte (gras, italique, souligné, barré, couleur), partagées par l'éditeur
/// de la note et par les cellules d'un tableau. Chacun fournit ce qui est déjà appliqué et ce qu'il faut faire.
@MainActor
enum FormatMenu {
    static func elements(
        style current: NoteBlock.Style,
        color: NoteBlock.TextColor?,
        toggle: @escaping (NoteBlock.Style) -> Void,
        setColor: @escaping (NoteBlock.TextColor?) -> Void
    ) -> [UIMenuElement] {
        styleActions(style: current, toggle: toggle) + [colorMenu(current: color, setColor: setColor)]
    }

    static func styleActions(style current: NoteBlock.Style, toggle: @escaping (NoteBlock.Style) -> Void) -> [UIAction] {
        func item(_ title: String, _ symbol: String, _ value: NoteBlock.Style) -> UIAction {
            UIAction(title: title, image: UIImage(systemName: symbol), state: current.contains(value) ? .on : .off) { _ in toggle(value) }
        }
        return [
            item(String(localized: "Gras", bundle: .module), "bold", .bold),
            item(String(localized: "Italique", bundle: .module), "italic", .italic),
            item(String(localized: "Souligné", bundle: .module), "underline", .underline),
            item(String(localized: "Barré", bundle: .module), "strikethrough", .strikethrough),
        ]
    }

    static func colorMenu(current: NoteBlock.TextColor?, setColor: @escaping (NoteBlock.TextColor?) -> Void) -> UIMenu {
        let ordinary = UIAction(
            title: String(localized: "Couleur ordinaire", bundle: .module),
            image: UIImage(systemName: "circle.slash"),
            state: current == nil ? .on : .off
        ) { _ in setColor(nil) }
        let colors = NoteBlock.TextColor.allCases.map { color in
            UIAction(
                title: name(of: color),
                image: UIImage(systemName: "circle.fill")?.withTintColor(BlockStyle.uiColor(for: color), renderingMode: .alwaysOriginal),
                state: current == color ? .on : .off
            ) { _ in setColor(color) }
        }
        return UIMenu(
            title: String(localized: "Couleur", bundle: .module),
            image: UIImage(systemName: "paintpalette"),
            children: [UIMenu(options: [.displayInline, .displayAsPalette], children: [ordinary] + colors)]
        )
    }

    private static func name(of color: NoteBlock.TextColor) -> String {
        switch color {
        case .red: String(localized: "Rouge", bundle: .module)
        case .orange: String(localized: "Orange", bundle: .module)
        case .yellow: String(localized: "Jaune", bundle: .module)
        case .green: String(localized: "Vert", bundle: .module)
        case .blue: String(localized: "Bleu", bundle: .module)
        case .purple: String(localized: "Violet", bundle: .module)
        }
    }
}
