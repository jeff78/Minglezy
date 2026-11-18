import PencilKit

#if canImport(UIKit)
    import UIKit
#elseif canImport(AppKit)
    import AppKit
#endif

/// Les dessins et les écritures à la main des notes (décision D86). Un dessin est enregistré en vectoriel, tel que PencilKit
/// le représente (`PKDrawing.dataRepresentation()`), pour qu'on puisse le reprendre : le fichier est `identifiant.drawing`.
/// Cette énumération le relit et en fait une image, pour la carte de la note et pour l'export.
///
/// Dans la note, un dessin suit le mode clair ou sombre, comme dans Notes : en sombre, il est posé sur le fond noir et l'encre
/// « noire » de PencilKit devient blanche (D139, remplace une partie de D86). L'export reste toujours sur papier blanc.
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

#if canImport(UIKit)
    /// Le dessin sur son papier, rogné autour du tracé : blanc en style clair, le fond de la note en style sombre. `nil` si
    /// le dessin est vide. Le plus grand côté ne dépasse pas `maxPixelSize` pixels, un petit dessin est montré à l'échelle
    /// `scale`.
    public static func image(
        of drawing: PKDrawing,
        scale: CGFloat = 2,
        maxPixelSize: CGFloat = 2400,
        style: UIUserInterfaceStyle = .light
    ) -> UIImage? {
        guard !drawing.strokes.isEmpty else { return nil }
        let area = drawing.bounds.insetBy(dx: -margin, dy: -margin)
        guard area.width > 0, area.height > 0 else { return nil }
        let factor = min(scale, maxPixelSize / max(area.width, area.height))

        var ink: UIImage?
        let traits = UITraitCollection(userInterfaceStyle: style)
        traits.performAsCurrent {
            ink = drawing.image(from: area, scale: factor)
        }
        guard let ink else { return nil }
        let paper = style == .dark ? UIColor.systemBackground.resolvedColor(with: traits) : UIColor.white

        let format = UIGraphicsImageRendererFormat()
        format.scale = factor
        format.opaque = true
        return UIGraphicsImageRenderer(size: area.size, format: format).image { context in
            paper.setFill()
            context.fill(CGRect(origin: .zero, size: area.size))
            ink.draw(in: CGRect(origin: .zero, size: area.size))
        }
    }

    /// Le dessin pour la carte de la note : une image qui a sa version claire et sa version sombre. Une `UIImageView` montre
    /// celle du mode en cours et change d'elle-même quand il change.
    public static func adaptiveImage(from data: Data, scale: CGFloat = 2, maxPixelSize: CGFloat = 2400) -> UIImage? {
        guard let drawing = drawing(from: data),
            let light = image(of: drawing, scale: scale, maxPixelSize: maxPixelSize, style: .light),
            let dark = image(of: drawing, scale: scale, maxPixelSize: maxPixelSize, style: .dark)
        else { return nil }
        let asset = UIImageAsset()
        asset.register(light, with: UITraitCollection(userInterfaceStyle: .light))
        asset.register(dark, with: UITraitCollection(userInterfaceStyle: .dark))
        return asset.image(with: UITraitCollection(userInterfaceStyle: .light))
    }

    /// L'image d'un dessin enregistré, `nil` s'il est vide ou illisible.
    public static func image(from data: Data, scale: CGFloat = 2, maxPixelSize: CGFloat = 2400) -> UIImage? {
        drawing(from: data).flatMap { image(of: $0, scale: scale, maxPixelSize: maxPixelSize) }
    }

#endif

    /// La taille du dessin sur son papier (le tracé et sa marge), en points arrondis vers le haut. `nil` s'il est vide ou illisible.
    public static func size(of data: Data) -> (width: Int, height: Int)? {
        guard let drawing = drawing(from: data), !drawing.strokes.isEmpty else { return nil }
        let area = drawing.bounds.insetBy(dx: -margin, dy: -margin)
        guard area.width > 0, area.height > 0 else { return nil }
        return (Int(area.width.rounded(.up)), Int(area.height.rounded(.up)))
    }

#if canImport(UIKit)
    /// Le dessin en PNG, pour l'export.
    public static func pngData(from data: Data) -> Data? {
        image(from: data)?.pngData()
    }
#elseif canImport(AppKit)
    /// Le dessin en PNG sur papier blanc, pour l'export.
    public static func pngData(from data: Data) -> Data? {
        guard let drawing = drawing(from: data), !drawing.strokes.isEmpty else { return nil }
        let area = drawing.bounds.insetBy(dx: -margin, dy: -margin)
        guard area.width > 0, area.height > 0 else { return nil }
        let factor = min(2, 2400 / max(area.width, area.height))
        let ink = drawing.image(from: area, scale: factor)
        let paper = NSImage(size: area.size, flipped: false) { rect in
            NSColor.white.setFill()
            rect.fill()
            ink.draw(in: rect)
            return true
        }
        guard let tiff = paper.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff) else { return nil }
        return bitmap.representation(using: .png, properties: [:])
    }
#endif
}
