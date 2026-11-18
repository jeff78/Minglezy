#if DEBUG && canImport(UIKit)
import AVFoundation
import CoreGraphics
import CoreText
import Foundation
import PencilKit
import UIKit

extension DemoData {
    /// Une note qui montre chaque sorte de pièce jointe (`-demo-attachments`) : un PDF de deux pages, un son de trois secondes,
    /// une vidéo de deux secondes, un lien, un lieu et un fichier texte. Les fichiers sont fabriqués ici, sans rien télécharger.
    /// Jamais chez un utilisateur (décision D47).
    public static func installAttachments(into services: AppServices, now: Date = .now) async throws {
        var note = Note(title: tr("Pièces jointes", "Attachments"), now: now)
        let temporary = FileManager.default.temporaryDirectory
            .appending(path: "demo-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }

        var blocks = [NoteBlock(kind: .paragraph, text: tr("Tout ce qu'on peut joindre à une note.", "Everything you can attach to a note."))]

        let pdf = temporary.appending(path: tr("Contrat de location.pdf", "Rental agreement.pdf"))
        try samplePDF().write(to: pdf)
        let sound = temporary.appending(path: tr("Mémo vocal.wav", "Voice memo.wav"))
        try sampleWAV(seconds: 3).write(to: sound)
        let video = temporary.appending(path: tr("Balade au parc.mp4", "Walk in the park.mp4"))
        if !hasNoVideo { try await sampleVideo(at: video) }
        let text = temporary.appending(path: tr("Liste de courses.txt", "Shopping list.txt"))
        try Data(tr("Pain\nLait\nPommes\n", "Bread\nMilk\nApples\n").utf8).write(to: text)

        var files = [
            (sound, tr("Mémo vocal", "Voice memo")),
            (pdf, tr("Contrat de location.pdf", "Rental agreement.pdf")), (text, tr("Liste de courses.txt", "Shopping list.txt")),
        ]
        if !hasNoVideo { files.insert((video, tr("Balade au parc.mp4", "Walk in the park.mp4")), at: 0) }
        for (url, name) in files {
            if let imported = try await services.notes.addAttachment(fileAt: url, name: name, noteId: note.id) {
                blocks.append(imported.block)
            }
        }
        // Avec `-demo-photos` (captures de la fiche, D164) : le son d'abord, puis une photo, à la place de l'aplat bleu de la vidéo.
        if hasPhotos {
            if let audio = blocks.firstIndex(where: { $0.kind == .audio }) {
                blocks.insert(blocks.remove(at: audio), at: 1)
            }
            if let url = Bundle.main.url(forResource: "demo-sunset-picnic", withExtension: "jpg"),
                let data = try? Data(contentsOf: url),
                let photo = try await services.notes.addImage(data, noteId: note.id)
            {
                blocks.insert(NoteBlock(kind: .image, attachmentId: photo), at: min(2, blocks.count))
            }
        }
        blocks.append(NoteBlock(kind: .link, text: "Apple", url: tr("https://www.apple.com/fr/", "https://www.apple.com/")))
        blocks.append(NoteBlock(kind: .place, text: tr("Tour Eiffel, Paris", "Eiffel Tower, Paris"), latitude: 48.8584, longitude: 2.2945))
        let drawingData = sampleDrawing().dataRepresentation()
        let drawingId = try await services.notes.addDrawing(drawingData, noteId: note.id)
        let drawingSize = DrawingRenderer.size(of: drawingData)
        blocks.append(NoteBlock(kind: .drawing, attachmentId: drawingId, width: drawingSize?.width, height: drawingSize?.height))
        // Une photo de document avec du texte imprimé, que la lecture de texte (D93) doit retrouver : « Facture électricité ».
        if let scanId = try await services.notes.addImage(sampleScan(), noteId: note.id) {
            blocks.append(NoteBlock(kind: .image, attachmentId: scanId))
        }
        blocks.append(NoteBlock(kind: .paragraph, text: tr("Fin de la note.", "End of the note.")))
        note.setBlocks(blocks)
        try await services.notes.save(note)
    }

    // MARK: - Fichiers d'exemple

    /// Une page blanche avec du texte imprimé en gros, comme une facture photographiée.
    static func sampleScan() -> Data {
        let size = CGSize(width: 1600, height: 560)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            for (index, line) in [tr("Facture électricité", "Electricity bill"), tr("Numéro 4821", "Number 4821")].enumerated() {
                (line as NSString).draw(
                    at: CGPoint(x: 60, y: 60 + 220 * CGFloat(index)),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 130), .foregroundColor: UIColor.black]
                )
            }
        }
        return image.jpegData(compressionQuality: 0.9) ?? Data()
    }

    /// Un dessin d'exemple : une maison sous un soleil, avec trois outils différents.
    static func sampleDrawing() -> PKDrawing {
        func stroke(_ points: [CGPoint], ink: PKInk, width: CGFloat) -> PKStroke {
            let controlPoints = points.enumerated().map { index, location in
                PKStrokePoint(
                    location: location,
                    timeOffset: Double(index) * 0.02,
                    size: CGSize(width: width, height: width),
                    opacity: 1,
                    force: 1,
                    azimuth: 0,
                    altitude: .pi / 2
                )
            }
            return PKStroke(ink: ink, path: PKStrokePath(controlPoints: controlPoints, creationDate: .now))
        }
        func circle(center: CGPoint, radius: CGFloat) -> [CGPoint] {
            (0...24).map { step in
                let angle = Double(step) / 24 * 2 * .pi
                return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
            }
        }
        let pen = PKInk(.pen, color: UIColor(red: 0.12, green: 0.36, blue: 0.7, alpha: 1))
        let marker = PKInk(.marker, color: UIColor(red: 1, green: 0.6, blue: 0, alpha: 1))
        let pencil = PKInk(.pencil, color: UIColor(red: 0.8, green: 0.2, blue: 0.2, alpha: 1))
        return PKDrawing(strokes: [
            stroke(circle(center: CGPoint(x: 300, y: 60), radius: 28), ink: marker, width: 14),
            stroke([CGPoint(x: 80, y: 140), CGPoint(x: 80, y: 240), CGPoint(x: 220, y: 240), CGPoint(x: 220, y: 140)], ink: pen, width: 5),
            stroke([CGPoint(x: 60, y: 150), CGPoint(x: 150, y: 80), CGPoint(x: 240, y: 150)], ink: pen, width: 5),
            stroke([CGPoint(x: 135, y: 240), CGPoint(x: 135, y: 190), CGPoint(x: 165, y: 190), CGPoint(x: 165, y: 240)], ink: pencil, width: 4),
            stroke([CGPoint(x: 20, y: 250), CGPoint(x: 340, y: 250)], ink: pen, width: 3),
        ])
    }

    /// Un PDF de deux pages avec un titre, pour essayer l'aperçu et le nombre de pages.
    static func samplePDF() -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &box, nil) else {
            return Data()
        }
        for page in 1...2 {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(red: 0.12, green: 0.36, blue: 0.7, alpha: 1))
            context.fill(CGRect(x: 0, y: 742, width: 595, height: 100))
            let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 32, nil)
            let attributes: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorFromContextAttributeName: true]
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
            context.textPosition = CGPoint(x: 40, y: 780)
            if let title = CFAttributedStringCreate(nil, "Contrat, page \(page)" as CFString, attributes as CFDictionary) {
                CTLineDraw(CTLineCreateWithAttributedString(title), context)
            }
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    /// Un la à 440 hertz, en WAV 16 bits mono.
    static func sampleWAV(seconds: Int, sampleRate: Int = 22_050) -> Data {
        let count = seconds * sampleRate
        var samples = Data(capacity: count * 2)
        for index in 0..<count {
            let fade = min(1, Double(index) / 2_000, Double(count - index) / 2_000)
            let value = Int16((sin(2 * .pi * 440 * Double(index) / Double(sampleRate)) * 9_000 * fade).rounded())
            withUnsafeBytes(of: value.littleEndian) { samples.append(contentsOf: $0) }
        }
        func le32(_ value: Int) -> Data { withUnsafeBytes(of: UInt32(value).littleEndian) { Data($0) } }
        func le16(_ value: Int) -> Data { withUnsafeBytes(of: UInt16(value).littleEndian) { Data($0) } }
        var wav = Data("RIFF".utf8)
        wav += le32(36 + samples.count)
        wav += Data("WAVEfmt ".utf8)
        wav += le32(16) + le16(1) + le16(1) + le32(sampleRate) + le32(sampleRate * 2) + le16(2) + le16(16)
        wav += Data("data".utf8) + le32(samples.count)
        return wav + samples
    }

    /// Une vidéo de vingt images en dégradé qui change de couleur.
    static func sampleVideo(at url: URL) async throws {
        let width = 320
        let height = 240
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height]
        )
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)

        for frame in 0..<20 {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32ARGB, nil, &buffer)
            guard let buffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer),
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue
            ) {
                let progress = CGFloat(frame) / 20
                context.setFillColor(CGColor(red: 0.2 + 0.6 * progress, green: 0.55, blue: 0.9 - 0.5 * progress, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
                context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.9))
                context.fillEllipse(in: CGRect(x: 40 + progress * 180, y: 90, width: 60, height: 60))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 10))
        }
        input.markAsFinished()
        await writer.finishWriting()
        if let error = writer.error { throw error }
    }
}
#endif
