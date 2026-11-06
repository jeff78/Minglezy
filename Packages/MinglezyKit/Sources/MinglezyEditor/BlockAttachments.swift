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
