import MinglezyCore
import UIKit

extension NSAttributedString.Key {
    /// Genre du bloc, porté par tous les caractères d'un paragraphe (voir `NoteBlock.Kind`).
    static let blockKind = NSAttributedString.Key("com.minglezy.blockKind")
    /// Gras, italique et souligné d'un caractère : un `Int` qui est la valeur de `NoteBlock.Style`.
    /// La police et le soulignement affichés s'en déduisent, c'est lui qui fait foi.
    static let inlineStyle = NSAttributedString.Key("com.minglezy.inlineStyle")
    /// Couleur d'un caractère : le nom d'un `NoteBlock.TextColor`, ou une chaîne vide pour la couleur ordinaire.
    static let inlineColor = NSAttributedString.Key("com.minglezy.inlineColor")
    /// Une mention (décision D113, jalon 5), portée par tous les caractères de « @Nom » : l'identifiant de la personne, un séparateur,
    /// puis le texte exact de la mention. Si le texte change (on y tape, on en efface un bout), la mention n'en est plus une.
    static let inlineMention = NSAttributedString.Key("com.minglezy.inlineMention")
    /// Un lien vers une autre note (décision D119), porté par tous les caractères du lien : l'identifiant de la note, un séparateur,
    /// puis le texte exact du lien (même forme qu'une mention). Si le texte change, le lien n'en est plus un.
    static let inlineNoteLink = NSAttributedString.Key("com.minglezy.inlineNoteLink")
    /// Le résultat d'un calcul (décision D119), porté par tous les caractères du résultat. Il se recalcule quand les nombres changent.
    static let inlineCalc = NSAttributedString.Key("com.minglezy.inlineCalc")
    /// Alignement d'un paragraphe, porté par tous ses caractères : la valeur d'un `NoteBlock.Alignment`.
    static let blockAlignment = NSAttributedString.Key("com.minglezy.blockAlignment")
}

/// La mise en forme d'un morceau de texte : gras, italique, souligné, barré et couleur.
struct InlineFormat: Equatable {
    var style: NoteBlock.Style = []
    var color: NoteBlock.TextColor?

    init(style: NoteBlock.Style = [], color: NoteBlock.TextColor? = nil) {
        self.style = style
        self.color = color
    }

    /// La mise en forme portée par les attributs d'un caractère (`inlineStyle` et `inlineColor`).
    init(attributes: [NSAttributedString.Key: Any]) {
        style = NoteBlock.Style(rawValue: (attributes[.inlineStyle] as? Int) ?? 0)
        color = (attributes[.inlineColor] as? String).flatMap(NoteBlock.TextColor.init(rawValue:))
    }

    var isPlain: Bool { style.isEmpty && color == nil }
}

extension NoteBlock.Kind {
    /// Les genres qui ne sont portés que par l'attribut `blockKind`, sans pièce jointe en début de paragraphe.
    var isTextKind: Bool {
        self == .title || self == .heading || self == .subheading || self == .quote || self == .monospaced
    }

    /// Les genres qui commencent par une puce, un numéro ou une case.
    var hasMarker: Bool {
        self == .bullet || self == .numbered || self == .checkbox
    }
}

/// Polices, espacements et couleurs de chaque genre de bloc.
enum BlockStyle {
    static var bodyFont: UIFont {
        .preferredFont(forTextStyle: .body)
    }

    /// Titre, sous-titre et titre secondaire descendent d'un cran bien visible chacun (décision D78) :
    /// environ 34, 28 et 20 points pour un texte courant de 17.
    static var titleFont: UIFont {
        boldFont(forTextStyle: .largeTitle)
    }

    static var headingFont: UIFont {
        boldFont(forTextStyle: .title1)
    }

    static var subheadingFont: UIFont {
        boldFont(forTextStyle: .title3)
    }

    /// Chasse fixe, un peu plus petite que le texte courant. La taille du texte choisie dans les réglages est déjà dans
    /// `bodyFont`, et l'éditeur se recharge quand elle change.
    static var monospacedFont: UIFont {
        .monospacedSystemFont(ofSize: bodyFont.pointSize * 0.94, weight: .regular)
    }

    private static func boldFont(forTextStyle style: UIFont.TextStyle) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style)
        let descriptor = base.fontDescriptor.withSymbolicTraits(.traitBold) ?? base.fontDescriptor
        return UIFont(descriptor: descriptor, size: 0)
    }

    /// Largeur réservée à la puce, au numéro ou à la case, aussi utilisée comme retrait des lignes suivantes.
    static var markerWidth: CGFloat {
        max(28, ceil(bodyFont.pointSize * 1.7))
    }

    /// Retrait du texte d'une citation, derrière sa barre.
    static let quoteIndent: CGFloat = 16
    /// Marge intérieure d'un bloc de texte.
    static let blockPadding: CGFloat = 8

    static func baseFont(for kind: NoteBlock.Kind) -> UIFont {
        switch kind {
        case .title: titleFont
        case .heading: headingFont
        case .subheading: subheadingFont
        case .monospaced: monospacedFont
        default: bodyFont
        }
    }

    /// La police d'un genre de bloc avec le gras et l'italique demandés.
    static func font(for kind: NoteBlock.Kind, style: NoteBlock.Style) -> UIFont {
        let base = baseFont(for: kind)
        var traits = base.fontDescriptor.symbolicTraits
        if style.contains(.bold) { traits.insert(.traitBold) }
        if style.contains(.italic) { traits.insert(.traitItalic) }
        guard traits != base.fontDescriptor.symbolicTraits,
            let descriptor = base.fontDescriptor.withSymbolicTraits(traits)
        else { return base }
        return UIFont(descriptor: descriptor, size: 0)
    }

    static func attributes(
        for kind: NoteBlock.Kind,
        checked: Bool = false,
        alignment: NoteBlock.Alignment = .leading
    ) -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 6
        switch alignment {
        case .leading: style.alignment = .natural
        case .center: style.alignment = .center
        case .trailing: style.alignment = .right
        case .justified: style.alignment = .justified
        }
        switch kind {
        case .title:
            style.paragraphSpacingBefore = 14
        case .heading:
            style.paragraphSpacingBefore = 10
        case .subheading:
            style.paragraphSpacingBefore = 6
        case .bullet, .numbered, .checkbox:
            style.headIndent = markerWidth
            style.paragraphSpacing = 4
        case .quote:
            style.firstLineHeadIndent = quoteIndent
            style.headIndent = quoteIndent
            style.paragraphSpacing = 2
        case .monospaced:
            style.firstLineHeadIndent = blockPadding
            style.headIndent = blockPadding
            style.tailIndent = -blockPadding
            style.paragraphSpacing = 2
        case .image, .table, .video, .audio, .file, .link, .place, .drawing, .graph:
            style.alignment = .natural
            style.paragraphSpacingBefore = 6
            style.paragraphSpacing = 10
        case .paragraph:
            break
        }
        var result: [NSAttributedString.Key: Any] = [
            .font: baseFont(for: kind),
            .paragraphStyle: style,
            .foregroundColor: checked ? UIColor.secondaryLabel : UIColor.label,
            .blockKind: kind.rawValue,
        ]
        if alignment != .leading, !kind.isAtomic { result[.blockAlignment] = alignment.rawValue }
        return result
    }

    /// Les attributs d'un genre de bloc, avec la mise en forme du texte par-dessus.
    /// Sert aux attributs de saisie : UIKit les fusionne avec les précédents, donc un style ou une couleur retirés doivent
    /// être écrits explicitement (à zéro, à la chaîne vide) et non simplement omis.
    static func attributes(
        for kind: NoteBlock.Kind,
        format: InlineFormat,
        checked: Bool = false,
        alignment: NoteBlock.Alignment = .leading
    ) -> [NSAttributedString.Key: Any] {
        var result = attributes(for: kind, checked: checked, alignment: alignment)
        result[.inlineStyle] = format.style.rawValue
        result[.inlineColor] = format.color?.rawValue ?? ""
        result[.blockAlignment] = alignment == .leading || kind.isAtomic ? "" : alignment.rawValue
        result[.font] = font(for: kind, style: format.style)
        result[.underlineStyle] = format.style.contains(.underline) ? NSUnderlineStyle.single.rawValue : 0
        result[.strikethroughStyle] = format.style.contains(.strikethrough) ? NSUnderlineStyle.single.rawValue : 0
        if let color = format.color { result[.foregroundColor] = uiColor(for: color) }
        return result
    }

    /// La teinte d'une couleur de texte. Pour les onze teintes nommées, elle est assombrie en mode clair pour rester lisible
    /// sur le fond blanc. Une couleur libre est rendue telle quelle.
    static func uiColor(for color: NoteBlock.TextColor) -> UIColor {
        if let rgb = color.components { return UIColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1) }
        func adaptive(light: (CGFloat, CGFloat, CGFloat), dark: UIColor) -> UIColor {
            UIColor { traits in
                traits.userInterfaceStyle == .dark ? dark : UIColor(red: light.0, green: light.1, blue: light.2, alpha: 1)
            }
        }
        switch color {
        case .red: return .systemRed
        case .orange: return adaptive(light: (0.82, 0.38, 0), dark: .systemOrange)
        case .yellow: return adaptive(light: (0.62, 0.47, 0), dark: .systemYellow)
        case .green: return adaptive(light: (0.10, 0.50, 0.20), dark: .systemGreen)
        case .blue: return .systemBlue
        case .purple: return .systemPurple
        case .teal: return .systemTeal
        case .indigo: return .systemIndigo
        case .pink: return .systemPink
        case .brown: return .systemBrown
        case .gray: return .systemGray
        default: return .label
        }
    }
}

/// Les mentions : une plage de texte « @Nom » qui désigne une personne du partage. Les liens vers une note (`inlineNoteLink`)
/// s'écrivent de la même façon : un identifiant, un séparateur, le texte.
enum Mention {
    static let separator = "\u{1F}"

    static func value(id: String, text: String) -> String { id + separator + text }

    /// L'identifiant et le texte d'une mention portée par un caractère, ou `nil` s'il n'en porte pas.
    static func parse(_ value: Any?) -> (id: String, text: String)? {
        guard let value = value as? String, let range = value.range(of: separator) else { return nil }
        return (String(value[..<range.lowerBound]), String(value[range.upperBound...]))
    }
}
