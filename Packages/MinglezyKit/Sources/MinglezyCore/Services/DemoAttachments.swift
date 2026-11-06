import AVFoundation
import CoreGraphics
import CoreText
import Foundation

extension DemoData {
    /// Une note qui montre chaque sorte de pièce jointe (`-demo-attachments`) : un PDF de deux pages, un son de trois secondes,
    /// une vidéo de deux secondes, un lien, un lieu et un fichier texte. Les fichiers sont fabriqués ici, sans rien télécharger.
    /// Jamais chez un utilisateur (décision D47).
    public static func installAttachments(into services: AppServices, now: Date = .now) async throws {
        var note = Note(title: "Pièces jointes", now: now)
        let temporary = FileManager.default.temporaryDirectory
            .appending(path: "demo-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temporary) }

        var blocks = [NoteBlock(kind: .paragraph, text: "Tout ce qu'on peut joindre à une note.")]

        let pdf = temporary.appending(path: "Contrat de location.pdf")
        try samplePDF().write(to: pdf)
        let sound = temporary.appending(path: "Mémo vocal.wav")
        try sampleWAV(seconds: 3).write(to: sound)
        let video = temporary.appending(path: "Balade au parc.mp4")
        try await sampleVideo(at: video)
        let text = temporary.appending(path: "Liste de courses.txt")
        try Data("Pain\nLait\nPommes\n".utf8).write(to: text)

        let files = [
            (video, "Balade au parc.mp4"), (sound, "Mémo vocal"),
            (pdf, "Contrat de location.pdf"), (text, "Liste de courses.txt"),
        ]
        for (url, name) in files {
            if let imported = try await services.notes.addAttachment(fileAt: url, name: name, noteId: note.id) {
                blocks.append(imported.block)
            }
        }
        blocks.append(NoteBlock(kind: .link, text: "Apple", url: "https://www.apple.com/fr/"))
        blocks.append(NoteBlock(kind: .place, text: "Tour Eiffel, Paris", latitude: 48.8584, longitude: 2.2945))
        blocks.append(NoteBlock(kind: .paragraph, text: "Fin de la note."))
        note.setBlocks(blocks)
        try await services.notes.save(note)
    }

    // MARK: - Fichiers d'exemple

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
