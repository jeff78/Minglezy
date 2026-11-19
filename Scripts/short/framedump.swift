// Liste chaque image de l'enregistrement : horodatage et écart moyen avec l'image précédente (0 = identique).
// Usage  framedump <recording.mp4> > frames.tsv
import AVFoundation

let asset = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let track = asset.tracks(withMediaType: .video).first!
let reader = try! AVAssetReader(asset: asset)
let output = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
output.alwaysCopiesSampleData = false
reader.add(output)
reader.startReading()
var previous: [UInt8] = []
let step = 6
while let buf = output.copyNextSampleBuffer() {
    guard let pb = CMSampleBufferGetImageBuffer(buf) else { continue }
    let pts = CMSampleBufferGetPresentationTimeStamp(buf).seconds
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb), bpr = CVPixelBufferGetBytesPerRow(pb)
    let base = CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to: UInt8.self)
    var sample: [UInt8] = []
    sample.reserveCapacity((w / step) * (h / step))
    var y = 0
    while y < h {
        var x = 0
        while x < w {
            let p = base + y * bpr + x * 4
            sample.append(UInt8((Int(p[0]) + Int(p[1]) * 2 + Int(p[2])) / 4))
            x += step
        }
        y += step
    }
    CVPixelBufferUnlockBaseAddress(pb, .readOnly)
    var diff = 0.0
    var changed = 0
    if previous.count == sample.count {
        for i in 0..<sample.count {
            let d = abs(Int(sample[i]) - Int(previous[i]))
            diff += Double(d)
            if d > 8 { changed += 1 }
        }
        diff /= Double(sample.count)
    } else { diff = -1 }
    previous = sample
    print(String(format: "%.4f\t%.3f\t%d", pts, diff, changed))
}
