import MinglezyCore
import UIKit

extension NSAttributedString.Key {
    /// Genre du bloc, porté par tous les caractères d'un paragraphe (voir `NoteBlock.Kind`).
    static let blockKind = NSAttributedString.Key("com.minglezy.blockKind")
    /// Gras, italique et souligné d'un caractère : un `Int` qui est la valeur de `NoteBlock.Style`.
    /// La police et le soulignement affichés s'en déduisent, c'est lui qui fait foi.
    static let inlineStyle = NSAttributedString.Key("com.minglezy.inlineStyle")
}

extension NoteBlock.Kind {
    /// Les genres qui ne sont portés que par l'attribut `blockKind`, sans pièce jointe en début de paragraphe.
    var isTextKind: Bool {
        self == .heading || self == .subheading || self == .quote || self == .monospaced
    }

    /// Les genres qui commencent par une puce, un numéro ou une case.
    var hasMarker: Bool {
        self == .bullet || self == .numbered || self == .checkbox
    }

    /// Les genres qui occupent un paragraphe à eux seuls, sans texte à écrire dedans.
    var isAtomic: Bool {
        self == .image || self == .table
    }
}

/// Polices, espacements et couleurs de chaque genre de bloc.
enum BlockStyle {
    static var bodyFont: UIFont {
        .preferredFont(forTextStyle: .body)
    }

    static var headingFont: UIFont {
        boldFont(forTextStyle: .title2)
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

    static func attributes(for kind: NoteBlock.Kind, checked: Bool = false) -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 6
        switch kind {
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
        case .image, .table:
            style.paragraphSpacingBefore = 6
            style.paragraphSpacing = 10
        case .paragraph:
            break
        }
        return [
            .font: baseFont(for: kind),
            .paragraphStyle: style,
            .foregroundColor: checked ? UIColor.secondaryLabel : UIColor.label,
            .blockKind: kind.rawValue,
        ]
    }

    /// Les attributs d'un genre de bloc, avec la mise en forme du texte (gras, italique, souligné) par-dessus.
    /// Sert aux attributs de saisie : UIKit les fusionne avec les précédents, donc un style retiré doit être écrit
    /// explicitement à zéro et non simplement omis.
    static func attributes(for kind: NoteBlock.Kind, inline: NoteBlock.Style, checked: Bool = false) -> [NSAttributedString.Key: Any] {
        var result = attributes(for: kind, checked: checked)
        result[.inlineStyle] = inline.rawValue
        result[.font] = font(for: kind, style: inline)
        result[.underlineStyle] = inline.contains(.underline) ? NSUnderlineStyle.single.rawValue : 0
        return result
    }
}
