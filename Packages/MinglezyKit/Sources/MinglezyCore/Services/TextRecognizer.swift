import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import Vision

/// Lit le texte imprimé d'une image ou d'un PDF, sur l'appareil, sans réseau (décision D93).
///
/// C'est du texte imprimé ou tapé (une page scannée, une capture d'écran, une affiche, une facture). L'écriture à la main
/// n'est pas lue de façon fiable (décision D90) : un dessin n'est jamais passé ici.
public enum TextRecognizer {
    /// Les langues lues quoi qu'il arrive, après celles de l'iPhone.
    static let baseLanguages = ["fr-FR", "en-US"]

    /// Les langues essayées, dans l'ordre : celles de l'iPhone que Vision sait lire, puis le français et l'anglais.
    /// Vision donne la priorité aux premières.
    static func languages(preferred: [String] = Locale.preferredLanguages, supported: [String]) -> [String] {
        var chosen: [String] = []
        func add(_ language: String) {
            if !chosen.contains(language) { chosen.append(language) }
        }
        // La langue et l'écriture complétées : « zh-TW » devient chinois en caractères traditionnels, « pt-PT » portugais latin.
        func written(_ identifier: String) -> (Locale.LanguageCode?, Locale.Script?) {
            let full = Locale.Language(identifier: Locale.Language(identifier: identifier).maximalIdentifier)
            return (full.languageCode, full.script)
        }
        for identifier in preferred {
            // Une correspondance exacte d'abord (« zh-Hant »), sinon la même langue dans la même écriture (« pt-PT » lit « pt-BR »).
            if let exact = supported.first(where: { $0.caseInsensitiveCompare(identifier) == .orderedSame }) {
                add(exact)
            } else if let close = supported.first(where: { written($0) == written(identifier) }) {
                add(close)
            }
        }
        baseLanguages.filter { supported.isEmpty || supported.contains($0) }.forEach(add)
        return chosen
    }
    /// Le plus long côté d'une image lue, en pixels : assez pour des petits caractères, sans surcharger la mémoire.
    static let maximumPixelSize = 3000
    /// Les pages d'un PDF lues, au plus. Une page qui a déjà du texte n'est pas relue par la vision.
    public static let maximumPDFPages = 30
    /// Au-delà, le texte d'une pièce jointe est coupé : un livre entier n'a pas à peser dans la base.
    static let maximumCharacters = 200_000
    /// Une page de PDF qui a au moins ce nombre de caractères a un vrai texte, il n'y a pas de scan à lire.
    static let textLayerThreshold = 20

    /// Une seule lecture à la fois, sur sa propre file. Vision bloque le fil qui l'appelle pendant tout son travail et garde sa
    /// propre file d'attente à capacité limitée : des lectures lancées ensemble depuis le réservoir de fils de Swift le
    /// bloquaient tout entier (constaté en test, huit lectures en parallèle ne finissaient jamais). La file série évite cela
    /// et ne prend aucun fil à l'app pendant qu'une image est lue.
    private static let queue = DispatchQueue(label: "minglezy.text-recognition", qos: .utility)

    private static func onQueue<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    /// Le texte d'une image du magasin, vide si rien n'est lu. `nil` si le fichier n'a pas pu être ouvert.
    public static func text(inImageAt url: URL) async -> String? {
        await onQueue {
            guard let image = cgImage(at: url) else { return nil }
            return clipped(recognize(image))
        }
    }

    /// Le texte d'un PDF : celui que le document porte déjà, et pour une page sans texte (un scan), celui que la vision y lit.
    /// `nil` si le fichier n'a pas pu être ouvert.
    public static func text(inPDFAt url: URL) async -> String? {
        await onQueue {
            guard let document = PDFDocument(url: url) else { return nil }
            var pages: [String] = []
            for index in 0 ..< min(document.pageCount, maximumPDFPages) {
                guard let page = document.page(at: index) else { continue }
                let own = (page.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if own.count >= textLayerThreshold {
                    pages.append(own)
                } else if let image = render(page) {
                    pages.append(recognize(image))
                }
            }
            return clipped(pages.filter { !$0.isEmpty }.joined(separator: "\n"))
        }
    }

    private static func clipped(_ text: String) -> String {
        text.count > maximumCharacters ? String(text.prefix(maximumCharacters)) : text
    }

    private static func cgImage(at url: URL) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// Une page de PDF dessinée sur fond blanc, à une taille qui permet de lire de petits caractères.
    private static func render(_ page: PDFPage) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let scale = CGFloat(maximumPixelSize) / max(bounds.width, bounds.height)
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        let width = Int(size.width.rounded(.up))
        let height = Int(size.height.rounded(.up))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Le repère d'un CGContext part du bas : la page se dessine à l'endroit sans retournement.
        context.scaleBy(x: scale, y: scale)
        page.draw(with: .mediaBox, to: context)
        return context.makeImage()
    }

    /// Le texte lu dans l'image, une ligne par ligne trouvée. Vide si la vision ne trouve rien ou échoue.
    static func recognize(_ image: CGImage) -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages(supported: (try? request.supportedRecognitionLanguages()) ?? baseLanguages)
        request.usesLanguageCorrection = true
        do {
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        } catch {
            return ""
        }
        return (request.results ?? [])
            .compactMap { $0.topCandidates(1).first?.string }
            .joined(separator: "\n")
    }
}
