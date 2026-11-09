import AVFoundation
import MapKit
import MinglezyCore
import MinglezyEditor
import PDFKit
import QuickLookThumbnailing
import UIKit

/// Ce que l'éditeur montre des pièces jointes d'une note : le titre, le détail et l'aperçu de chacune (décision D84).
enum AttachmentCards {
    /// Les services prêtés à l'éditeur. Ils lisent les fichiers du magasin et ne touchent jamais à la base.
    @MainActor
    static func media(store: AttachmentStore) -> EditorMedia {
        EditorMedia(
            card: { content(for: $0, store: store) },
            thumbnail: { await AttachmentThumbnails.thumbnail(for: $0, store: store) },
            audioURL: { store.readableURL(for: $0) }
        )
    }

    static func content(for block: NoteBlock, store: AttachmentStore) -> AttachmentCardContent {
        switch block.kind {
        case .link:
            let url = block.linkURL
            let host = url.map(LinkAddress.displayHost(of:)) ?? block.url ?? ""
            return AttachmentCardContent(title: block.text.isEmpty ? host : block.text, subtitle: host, symbol: "link")
        case .place:
            return AttachmentCardContent(
                title: block.text.isEmpty ? String(localized: "Lieu", bundle: .module) : block.text,
                subtitle: String(localized: "Ouvrir dans Plans", bundle: .module),
                symbol: "mappin.and.ellipse"
            )
        case .drawing:
            guard let id = block.attachmentId, store.fileExists(id: id) else {
                return AttachmentCardContent(
                    title: String(localized: "Dessin", bundle: .module),
                    subtitle: String(localized: "Ce dessin n'est pas sur cet iPhone", bundle: .module),
                    symbol: "scribble",
                    isUnavailable: true
                )
            }
            return AttachmentCardContent(
                title: String(localized: "Dessin", bundle: .module),
                subtitle: String(localized: "Touche pour modifier", bundle: .module),
                symbol: "scribble"
            )
        case .graph:
            let isValid = GraphFunction(text: block.text) != nil
            return AttachmentCardContent(
                title: block.text.isEmpty ? String(localized: "Graphique", bundle: .module) : block.text,
                subtitle: isValid
                    ? String(localized: "Touche pour modifier", bundle: .module)
                    : String(localized: "Je ne sais pas tracer cette fonction", bundle: .module),
                symbol: "chart.xyaxis.line"
            )
        case .video, .audio, .file:
            return fileContent(for: block, store: store)
        default:
            return AttachmentCardContent(title: block.text, symbol: "paperclip")
        }
    }

    private static func fileContent(for block: NoteBlock, store: AttachmentStore) -> AttachmentCardContent {
        let fallbackTitle: String
        let symbol: String
        switch block.kind {
        case .video:
            fallbackTitle = String(localized: "Vidéo", bundle: .module)
            symbol = "video"
        case .audio:
            fallbackTitle = String(localized: "Enregistrement", bundle: .module)
            symbol = "waveform"
        default:
            fallbackTitle = String(localized: "Fichier", bundle: .module)
            symbol = "doc"
        }
        let title = block.text.isEmpty ? fallbackTitle : block.text

        guard let id = block.attachmentId, store.fileExists(id: id) else {
            return AttachmentCardContent(
                title: title,
                subtitle: String(localized: "Ce fichier n'est pas sur cet iPhone", bundle: .module),
                symbol: symbol,
                isUnavailable: true
            )
        }

        let size = store.byteCount(for: id) ?? 0
        var details: [String] = []
        if block.kind == .file {
            let fileExtension = store.fileExtension(for: id)
            details.append(fileExtension.uppercased())
            if fileExtension == "pdf", let url = store.readableURL(for: id), let pages = CGPDFDocument(url as CFURL)?.numberOfPages,
                pages > 0
            {
                details.append(String(format: String(localized: "%lld pages", bundle: .module), pages))
            }
        }
        details.append(ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file))
        if size > AttachmentLimits.maximumSyncBytes {
            // Un fichier trop gros pour iCloud reste ici : la note le dit plutôt que de laisser croire qu'il voyage.
            details.append(String(localized: "Reste sur cet iPhone", bundle: .module))
        }
        return AttachmentCardContent(title: title, subtitle: details.joined(separator: " · "), symbol: symbol)
    }
}

/// Les aperçus des vidéos, des fichiers et des lieux. Ils sont gardés en mémoire : l'éditeur recrée les cartes en défilant.
@MainActor
enum AttachmentThumbnails {
    private static let cache = NSCache<NSString, UIImage>()

    /// Oublie les aperçus gardés. Appelé quand les notes se verrouillent : l'aperçu d'un fichier chiffré ne reste pas en mémoire.
    static func forgetAll() {
        cache.removeAllObjects()
    }

    static func thumbnail(for block: NoteBlock, store: AttachmentStore) async -> UIImage? {
        let key: String
        switch block.kind {
        case .video:
            guard let id = block.attachmentId, store.fileExists(id: id) else { return nil }
            key = id.uuidString
        case .file, .drawing:
            // Un dessin repris ou un PDF annoté garde son identifiant : la date de son fichier dit si l'aperçu gardé est encore le bon.
            guard let id = block.attachmentId, store.fileExists(id: id) else { return nil }
            let modified = (try? store.fileURL(for: id).resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            key = "\(id.uuidString) \(modified?.timeIntervalSince1970 ?? 0)"
        case .graph:
            guard !block.text.isEmpty else { return nil }
            key = "graph \(block.text)"
        case .place:
            guard let latitude = block.latitude, let longitude = block.longitude else { return nil }
            key = "place \(latitude) \(longitude)"
        default:
            return nil
        }
        if let cached = cache.object(forKey: key as NSString) { return cached }

        let image: UIImage?
        // Le fichier d'une note verrouillée se lit par sa copie déchiffrée (D129).
        let readable = block.attachmentId.flatMap(store.readableURL(for:))
        switch block.kind {
        case .video:
            guard let readable else { return nil }
            image = await videoFrame(at: readable)
        case .file:
            guard let readable else { return nil }
            image = await fileThumbnail(at: readable)
        case .drawing:
            guard let readable else { return nil }
            image = await drawingImage(at: readable)
        case .graph:
            image = GraphRenderer.image(for: block.text)
        default:
            image = await mapSnapshot(latitude: block.latitude ?? 0, longitude: block.longitude ?? 0)
        }
        if let image { cache.setObject(image, forKey: key as NSString) }
        return image
    }

    /// Une image de la vidéo, prise un peu après le début pour éviter un premier plan noir.
    @concurrent
    private static func videoFrame(at url: URL) async -> UIImage? {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        let time = CMTime(seconds: duration.isFinite ? min(0.5, duration / 2) : 0, preferredTimescale: 600)
        guard let result = try? await generator.image(at: time) else { return nil }
        return UIImage(cgImage: result.image)
    }

    /// Le dessin sur son papier, clair ou sombre selon la note (D139), `nil` s'il est vide.
    @concurrent
    private static func drawingImage(at url: URL) async -> UIImage? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return DrawingRenderer.adaptiveImage(from: data, scale: 2, maxPixelSize: 1200)
    }

    /// L'aperçu d'un fichier : la première page d'un PDF, sinon ce que le système sait en faire, à défaut son icône.
    @concurrent
    private static func fileThumbnail(at url: URL) async -> UIImage? {
        if url.pathExtension.lowercased() == "pdf", let page = PDFDocument(url: url)?.page(at: 0) {
            return page.thumbnail(of: CGSize(width: 224, height: 224), for: .cropBox)
        }
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: 112, height: 112),
            scale: 3,
            representationTypes: .all
        )
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
    }

    /// Un plan centré sur le lieu. Il demande le réseau : sans lui, la carte garde son symbole.
    @concurrent
    private static func mapSnapshot(latitude: Double, longitude: Double) async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            latitudinalMeters: 700,
            longitudinalMeters: 700
        )
        options.size = CGSize(width: 640, height: 360)
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }
        return snapshot.image
    }
}
