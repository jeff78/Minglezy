import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Réduit et compresse une image avant de la stocker.
public enum ImageEncoder {
    public struct Encoded: Sendable {
        public let data: Data
        public let width: Int
        public let height: Int
    }

    /// Produit un JPEG dont le plus grand côté ne dépasse pas `maxPixelSize`.
    /// L'orientation EXIF est appliquée et une image plus petite n'est jamais agrandie.
    public static func jpeg(from data: Data, maxPixelSize: Int = 1600, quality: Double = 0.8) -> Encoded? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }

        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let originalWidth = properties?[kCGImagePropertyPixelWidth] as? Int ?? maxPixelSize
        let originalHeight = properties?[kCGImagePropertyPixelHeight] as? Int ?? maxPixelSize
        let target = min(maxPixelSize, max(originalWidth, originalHeight))

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: target,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let destinationOptions = [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        CGImageDestinationAddImage(destination, image, destinationOptions)
        guard CGImageDestinationFinalize(destination) else { return nil }

        return Encoded(data: output as Data, width: image.width, height: image.height)
    }
}
