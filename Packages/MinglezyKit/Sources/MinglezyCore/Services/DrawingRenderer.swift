import PencilKit
import UIKit

/// Les dessins et les écritures à la main des notes (décision D86). Un dessin est enregistré en vectoriel, tel que PencilKit
/// le représente (`PKDrawing.dataRepresentation()`), pour qu'on puisse le reprendre : le fichier est `identifiant.drawing`.
/// Cette énumération le relit et en fait une image, pour la carte de la note et pour l'export.
///
/// Un dessin est toujours posé sur du papier blanc, en style clair, même en mode sombre : l'encre « noire » de PencilKit
/// devient blanche en mode sombre, et la carte, l'éditeur et l'export montrent donc le même dessin.
public enum DrawingRenderer {
    public static let fileExtension = "drawing"
    public static let mimeType = "application/vnd.minglezy.drawing"

    /// La marge de papier autour du tracé, en points.
    public static let margin: CGFloat = 24

    /// Le dessin d'un fichier, `nil` si les données ne sont pas un dessin lisible.
    public static func drawing(from data: Data) -> PKDrawing? {
        try? PKDrawing(data: data)
    }

    /// Vrai si les données ne sont pas un dessin, ou si le dessin ne contient aucun trait.
    public static func isEmpty(_ data: Data) -> Bool {
        drawing(from: data)?.strokes.isEmpty ?? true
    }

    /// Le dessin sur papier blanc, rogné autour du tracé. `nil` si le dessin est vide. Le plus grand côté ne dépasse pas
    /// `maxPixelSize` pixels, un petit dessin est montré à l'échelle `scale`.
    public static func image(of drawing: PKDrawing, scale: CGFloat = 2, maxPixelSize: CGFloat = 2400) -> UIImage? {
        guard !drawing.strokes.isEmpty else { return nil }
        let area = drawing.bounds.insetBy(dx: -margin, dy: -margin)
        guard area.width > 0, area.height > 0 else { return nil }
        let factor = min(scale, maxPixelSize / max(area.width, area.height))

        var ink: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            ink = drawing.image(from: area, scale: factor)
        }
        guard let ink else { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = factor
        format.opaque = true
        return UIGraphicsImageRenderer(size: area.size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: area.size))
            ink.draw(in: CGRect(origin: .zero, size: area.size))
        }
    }

    /// L'image d'un dessin enregistré, `nil` s'il est vide ou illisible.
    public static func image(from data: Data, scale: CGFloat = 2, maxPixelSize: CGFloat = 2400) -> UIImage? {
        drawing(from: data).flatMap { image(of: $0, scale: scale, maxPixelSize: maxPixelSize) }
    }

    /// La taille du dessin sur son papier (le tracé et sa marge), en points arrondis vers le haut. `nil` s'il est vide ou illisible.
    public static func size(of data: Data) -> (width: Int, height: Int)? {
        guard let drawing = drawing(from: data), !drawing.strokes.isEmpty else { return nil }
        let area = drawing.bounds.insetBy(dx: -margin, dy: -margin)
        guard area.width > 0, area.height > 0 else { return nil }
        return (Int(area.width.rounded(.up)), Int(area.height.rounded(.up)))
    }

    /// Le dessin en PNG, pour l'export.
    public static func pngData(from data: Data) -> Data? {
        image(from: data)?.pngData()
    }
}
