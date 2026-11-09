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
        setColor: @escaping (NoteBlock.TextColor?) -> Void,
        pickCustom: @escaping () -> Void
    ) -> [UIMenuElement] {
        styleActions(style: current, toggle: toggle) + [colorMenu(current: color, setColor: setColor, pickCustom: pickCustom)]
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

    static func colorMenu(
        current: NoteBlock.TextColor?,
        setColor: @escaping (NoteBlock.TextColor?) -> Void,
        pickCustom: @escaping () -> Void
    ) -> UIMenu {
        let ordinary = UIAction(
            title: String(localized: "Couleur ordinaire", bundle: .module),
            image: UIImage(systemName: "circle.slash"),
            state: current == nil ? .on : .off
        ) { _ in setColor(nil) }
        let colors = NoteBlock.TextColor.presets.map { color in
            UIAction(
                title: name(of: color),
                image: UIImage(systemName: "circle.fill")?.withTintColor(BlockStyle.uiColor(for: color), renderingMode: .alwaysOriginal),
                state: current == color ? .on : .off
            ) { _ in setColor(color) }
        }
        // Toute autre couleur : le sélecteur du système (spectre, curseurs, code hexadécimal).
        let isCustom = current.map { !$0.isPreset } ?? false
        let custom = UIAction(
            title: String(localized: "Autre couleur…", bundle: .module),
            image: UIImage(systemName: "eyedropper"),
            state: isCustom ? .on : .off
        ) { _ in pickCustom() }
        let rows = swatchRows([ordinary] + colors).map { UIMenu(options: [.displayInline, .displayAsPalette], children: $0) }
        return UIMenu(
            title: String(localized: "Couleur", bundle: .module),
            image: UIImage(systemName: "paintpalette"),
            children: rows + [UIMenu(options: .displayInline, children: [custom])]
        )
    }

    /// Les pastilles par rangées de six, pour que la palette reste lisible quand les couleurs sont nombreuses.
    private static func swatchRows(_ actions: [UIAction]) -> [[UIAction]] {
        stride(from: 0, to: actions.count, by: 6).map { Array(actions[$0 ..< min($0 + 6, actions.count)]) }
    }

    private static func name(of color: NoteBlock.TextColor) -> String {
        switch color {
        case .red: String(localized: "Rouge", bundle: .module)
        case .orange: String(localized: "Orange", bundle: .module)
        case .yellow: String(localized: "Jaune", bundle: .module)
        case .green: String(localized: "Vert", bundle: .module)
        case .teal: String(localized: "Turquoise", bundle: .module)
        case .blue: String(localized: "Bleu", bundle: .module)
        case .indigo: String(localized: "Indigo", bundle: .module)
        case .purple: String(localized: "Violet", bundle: .module)
        case .pink: String(localized: "Rose", bundle: .module)
        case .brown: String(localized: "Marron", bundle: .module)
        case .gray: String(localized: "Gris", bundle: .module)
        default: String(localized: "Couleur", bundle: .module)
        }
    }
}

/// Le sélecteur de couleurs du système, ouvert depuis le menu « Couleur » pour choisir une couleur libre.
/// La couleur est appliquée quand le sélecteur se ferme, pas à chaque déplacement du doigt dans le spectre.
@MainActor
final class CustomColorPicker: NSObject, UIColorPickerViewControllerDelegate {
    /// Le sélecteur n'est tenu que faiblement par son contrôleur : on garde le délégué en vie jusqu'à la fermeture.
    private static var current: CustomColorPicker?

    private let apply: (NoteBlock.TextColor) -> Void
    private let restoreFocus: () -> Void
    private var chosen: UIColor?

    private init(apply: @escaping (NoteBlock.TextColor) -> Void, restoreFocus: @escaping () -> Void) {
        self.apply = apply
        self.restoreFocus = restoreFocus
    }

    /// Ouvre le sélecteur au-dessus de l'écran qui contient `view`. Sans écran, il ne se passe rien.
    static func present(
        from view: UIView,
        initial: NoteBlock.TextColor?,
        apply: @escaping (NoteBlock.TextColor) -> Void,
        restoreFocus: @escaping () -> Void
    ) {
        // Le menu qui vient de se refermer occupe encore l'écran un instant : présenter tout de suite est ignoré.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            show(from: view, initial: initial, apply: apply, restoreFocus: restoreFocus)
        }
    }

    private static func show(
        from view: UIView,
        initial: NoteBlock.TextColor?,
        apply: @escaping (NoteBlock.TextColor) -> Void,
        restoreFocus: @escaping () -> Void
    ) {
        // On part de la racine de la fenêtre puis du dernier écran présenté. Le premier contrôleur de la chaîne des répondeurs
        // ne convient plus depuis qu'une note s'ouvre dans la pile de navigation (D131) : il peut être un contrôleur interne
        // de SwiftUI, hors de la hiérarchie qui présente, et la présentation est alors ignorée.
        var responder: UIResponder? = view
        while let next = responder, !(next is UIViewController) { responder = next.next }
        guard var presenter = view.window?.rootViewController ?? (responder as? UIViewController) else { return }
        while let presented = presenter.presentedViewController, !presented.isBeingDismissed { presenter = presented }
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.title = String(localized: "Couleur", bundle: .module)
        picker.selectedColor = initial.map(BlockStyle.uiColor(for:)) ?? .label
        let delegate = CustomColorPicker(apply: apply, restoreFocus: restoreFocus)
        current = delegate
        picker.delegate = delegate
        presenter.present(picker, animated: true)
    }

    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
        chosen = color
    }

    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {
        defer { Self.current = nil }
        restoreFocus()
        guard let chosen else { return }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        // Un jeu de couleurs étendu (P3) est ramené au sRGB : un composant hors de 0 à 1 est borné par `TextColor`.
        let resolved = chosen.resolvedColor(with: viewController.traitCollection)
        guard resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return }
        apply(NoteBlock.TextColor(red: Double(red), green: Double(green), blue: Double(blue)))
    }
}
