import ImageIO
import MinglezyCore
import SwiftUI
import UIKit

/// La première image d'une note, en petit, pour la galerie. Les vignettes lues sont gardées en mémoire.
struct NoteThumbnail: View {
    let imageId: UUID
    let attachments: AttachmentStore
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.secondary.opacity(0.12)
            }
        }
        .task(id: imageId) { image = await ThumbnailCache.image(id: imageId, attachments: attachments) }
        .accessibilityHidden(true)
    }
}

@MainActor
private enum ThumbnailCache {
    private static let cache = NSCache<NSUUID, UIImage>()

    static func image(id: UUID, attachments: AttachmentStore) async -> UIImage? {
        if let cached = cache.object(forKey: id as NSUUID) { return cached }
        guard let image = await decode(url: attachments.fileURL(for: id)) else { return nil }
        cache.setObject(image, forKey: id as NSUUID)
        return image
    }

    @concurrent
    private static func decode(url: URL) async -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 600,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: thumbnail)
    }
}
