import MinglezyCore
import UIKit

extension NSAttributedString.Key {
    /// Genre du bloc, porté par tous les caractères d'un paragraphe (voir `NoteBlock.Kind`).
    static let blockKind = NSAttributedString.Key("com.minglezy.blockKind")
}

/// Polices, espacements et couleurs de chaque genre de bloc.
enum BlockStyle {
    static var bodyFont: UIFont {
        .preferredFont(forTextStyle: .body)
    }

    static var headingFont: UIFont {
        let base = UIFont.preferredFont(forTextStyle: .title2)
        let descriptor = base.fontDescriptor.withSymbolicTraits(.traitBold) ?? base.fontDescriptor
        return UIFont(descriptor: descriptor, size: 0)
    }

    /// Largeur réservée à la puce ou à la case, aussi utilisée comme retrait des lignes suivantes.
    static var markerWidth: CGFloat {
        max(28, ceil(bodyFont.pointSize * 1.7))
    }

    static func attributes(for kind: NoteBlock.Kind, checked: Bool = false) -> [NSAttributedString.Key: Any] {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.paragraphSpacing = 6
        switch kind {
        case .heading:
            style.paragraphSpacingBefore = 10
        case .bullet, .checkbox:
            style.headIndent = markerWidth
            style.paragraphSpacing = 4
        case .image:
            style.paragraphSpacingBefore = 6
            style.paragraphSpacing = 10
        case .paragraph:
            break
        }
        return [
            .font: kind == .heading ? headingFont : bodyFont,
            .paragraphStyle: style,
            .foregroundColor: checked ? UIColor.secondaryLabel : UIColor.label,
            .blockKind: kind.rawValue,
        ]
    }
}
