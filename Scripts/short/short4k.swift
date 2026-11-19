// Monte le Short vertical de présentation de Minglezy (YouTube Shorts, 2160 x 3840, 24 i/s, en-US). Repris de l'outil du Short
// Kivoform (même rythme, mêmes transitions) : deux fonds, texte mot par mot et surligneur, arche entre deux plans, iPhone
// officiel, cartes posées à côté de l'iPhone. Storyboard : docs/video/short/script.md.
// Mise en page sur une base 1080 x 1920 rendue au double, aucune image agrandie : l'iPhone est filmé en 1206 x 2622 et montré
// moins haut. Zone sûre (base 1080) : 220 en haut, 520 en bas, 170 à droite, 60 à gauche. Textes, cartes et iPhone y restent.
// Règles d'Apple (cadre officiel) : l'iPhone reste droit et entier, apparaît et disparaît en fondu, rien ne le chevauche,
// l'arche ne balaie jamais un plan où il est visible, le badge de l'App Store est fixe sur la carte de fin.
// Usage, depuis la racine du dépôt (voir Scripts/short/make.sh) :
//   short4k <out.mp4> [--take build/short/take] [--still t,t,... [--safe]] [--cover <couverture.png>]
import AppKit
import AVFoundation
import CoreText
import ImageIO
import VideoToolbox

let args = CommandLine.arguments
func option(_ name: String) -> String? { args.firstIndex(of: name).map { args[$0 + 1] } }
guard args.count >= 2 else { print("usage: short4k out.mp4 [--take dossier] [--still t,t] [--safe] [--cover png]"); exit(2) }
let outURL = URL(fileURLWithPath: args[1])
let stills: [Double]? = option("--still").map { $0.split(separator: ",").map { Double($0)! } }
let iconPath = option("--icon") ?? "Minglezy/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
let bezelPath = option("--bezel") ?? "docs/video/short/assets/iphone-18-pro-black.png"
let badgePath = option("--badge") ?? "docs/video/short/assets/app-store-badge.svg"
let takePath = option("--take") ?? "build/short/take"

// MARK: Réglages

let W = 1080, H = 1920          // base de la mise en page (9:16)
let PX = 2                      // facteur de rendu : 2160 x 3840
let FPS = 24                    // cadence du Short Kivoform
let win = 0.3                   // demi-durée d'une transition, centrée sur le début du plan
let wordStep = 0.14             // écart entre deux mots qui apparaissent
let wordFade = 0.28             // passage d'un mot du gris à sa couleur

let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let bitmapInfo = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
func hex(_ v: Int, _ a: Double = 1) -> CGColor {
    CGColor(srgbRed: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, alpha: a)
}
func gray(_ v: Double, _ a: Double = 1) -> CGColor { CGColor(gray: v, alpha: a) }
// Couleurs de l'icône (bleu, indigo, violet du « M »), un peu assombries pour que le texte blanc se lise, et indigo de l'app
// (AccentColor, 79 91 213).
let brandStops = [hex(0x2A8FF2), hex(0x6560EE), hex(0x9255EC)]
let accent = hex(0x4F5BD5), ink = hex(0x16161D), muted = hex(0x5A6573), soft = hex(0xF1F2FC), good = hex(0x34A853)
let underlineLight = hex(0x7068FA, 0.9)
let cardShadow = hex(0x2A2F8C, 0.16)

// MARK: Outils

func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
func smooth(_ x: Double) -> Double { let x = clamp(x); return x * x * (3 - 2 * x) }
func easeInOut(_ x: Double) -> Double { let x = clamp(x); return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }
func easeOutBack(_ x: Double) -> Double { let x = clamp(x), c = 1.70158; return 1 + (c + 1) * pow(x - 1, 3) + c * pow(x - 1, 2) }
func span(_ t: Double, _ a: Double, _ b: Double) -> Double { clamp((t - a) / (b - a)) }

/// Rectangle donné depuis le haut de l'image (repère CG, origine en bas).
func topRect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect { CGRect(x: x, y: Double(H) - y - h, width: w, height: h) }
func font(_ size: CGFloat, _ weight: NSFont.Weight = .bold) -> NSFont { NSFont.systemFont(ofSize: size, weight: weight) }
func line(_ text: String, _ font: NSFont, _ color: CGColor, kern: CGFloat = 0) -> CTLine {
    CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font as CTFont,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        NSAttributedString.Key(kCTKernAttributeName as String): kern,
    ]))
}
func width(_ l: CTLine) -> Double { CTLineGetTypographicBounds(l, nil, nil, nil) }
func draw(_ ctx: CGContext, _ l: CTLine, x: Double, baseline: Double) {
    ctx.textPosition = CGPoint(x: x, y: Double(H) - baseline)
    CTLineDraw(l, ctx)
}
func loadImage(_ path: String) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
    return CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
}
func symbol(_ name: String, _ size: CGFloat, _ color: NSColor) -> CGImage {
    let config = NSImage.SymbolConfiguration(pointSize: size, weight: .bold).applying(.init(paletteColors: [color]))
    let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)!.withSymbolConfiguration(config)!
    let scale = 6.0
    let ctx = CGContext(data: nil, width: Int(ceil(image.size.width * scale)), height: Int(ceil(image.size.height * scale)),
                        bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: bitmapInfo)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    image.draw(in: NSRect(x: 0, y: 0, width: ctx.width, height: ctx.height))
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()!
}
func drawSymbol(_ ctx: CGContext, _ img: CGImage, center: CGPoint, h: Double) {
    let w = h * Double(img.width) / Double(img.height)
    ctx.draw(img, in: topRect(center.x - w / 2, center.y - h / 2, w, h))
}
/// Image vectorielle (le badge d'Apple est un SVG) rendue nette à la hauteur voulue, en pixels de la vidéo.
func rasterize(_ path: String, height: Double) -> CGImage? {
    guard let image = NSImage(contentsOfFile: path), image.size.height > 0 else { return nil }
    let h = Int(height), w = Int((height * image.size.width / image.size.height).rounded(.up))
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: rgb, bitmapInfo: bitmapInfo)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
    image.draw(in: NSRect(x: 0, y: 0, width: w, height: h))
    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()
}

guard let icon = loadImage(iconPath) else { print("icône illisible \(iconPath)"); exit(1) }
guard let bezel = loadImage(bezelPath) else { print("cadre illisible \(bezelPath)"); exit(1) }
let badgeH = 96.0
guard let badge = rasterize(badgePath, height: badgeH * Double(PX)) else { print("badge de l'App Store illisible \(badgePath)"); exit(1) }

// MARK: Plans

enum Background { case light, brand }
enum Entry { case none, fade, arch(fromRight: Bool) }
/// Texte du plan : « | » passe à la ligne, *mots* entre astérisques = mots clés (surligneur). Centré sur l'image.
/// `delay` : attente avant le premier mot, après la transition d'entrée.
struct Caption {
    let markup: String
    var size: CGFloat = 88
    var centerY = 350.0
    var delay = 0.0
}
struct Plan {
    let n: Int
    let start: Double
    let bg: Background
    let entry: Entry
    var phone: CGRect? = nil               // iPhone officiel (repère CG de la base)
    var caption: Caption? = nil
    var extra: ((CGContext, Double) -> Void)? = nil
    var arc = CGPoint(x: 160, y: 1780)
}

/// Zone sûre commune à TikTok et YouTube Shorts, repère du haut (base 1080 x 1920).
let safe = CGRect(x: 60, y: 220, width: 850, height: 1180)

// iPhone 18 Pro officiel (cadre d'Apple 1350 x 2760, écran de 1206 x 2622 à partir de (72, 69)), droit. 920 de haut dans la
// zone sûre, sous le texte.
let screenInBezel = CGRect(x: 72, y: 69, width: 1206, height: 2622)
func phoneRect(cx: Double, top: Double, h: Double = 920) -> CGRect {
    let w = h * Double(bezel.width) / Double(bezel.height)
    return topRect(cx - w / 2, top, w, h)
}
/// Colonne du texte : centrée sur l'image, de 130 à 950 (la colonne des boutons des plateformes commence à 910, les lignes
/// centrées restent plus étroites).
let textBox = (x: 130.0, w: 820.0)

// MARK: Texte mot par mot

struct Word { let text: String; let key: Bool; let x: Double; let w: Double; let line: Int; let index: Int }
struct Laid { let words: [Word]; let baselines: [Double]; let size: CGFloat; let top: Double; let bottom: Double }

func layout(_ c: Caption) -> Laid {
    let f = font(c.size)
    let space = width(line(" ", f, ink))
    let box = textBox
    let lineH = Double(c.size) * 1.16
    let rows = c.markup.split(separator: "|").map(String.init)
    var words: [Word] = []
    var index = 0
    var inKey = false
    for (r, row) in rows.enumerated() {
        var items: [(String, Bool, Double)] = []
        for raw in row.split(separator: " ") {
            var s = String(raw)
            var key = inKey
            if s.hasPrefix("*") { s.removeFirst(); key = true; inKey = true }
            if s.hasSuffix("*") { s.removeLast(); inKey = false }
            items.append((s, key, width(line(s, f, ink))))
        }
        let total = items.map(\.2).reduce(0, +) + space * Double(items.count - 1)
        if total > box.w + 1 { print("texte trop large (\(Int(total)) > \(Int(box.w))) : \(row)") }
        var x = box.x + (box.w - total) / 2
        for it in items {
            words.append(Word(text: it.0, key: it.1, x: x, w: it.2, line: r, index: index))
            x += it.2 + space
            index += 1
        }
    }
    let total = lineH * Double(rows.count)
    let top = c.centerY - total / 2
    let baselines = (0..<rows.count).map { top + lineH * Double($0) + Double(c.size) * 0.92 }
    return Laid(words: words, baselines: baselines, size: c.size, top: top, bottom: top + total)
}

/// Chaque mot entre en gris clair et monte légèrement, puis prend sa couleur ; une fois tout le texte posé, le surligneur
/// se dessine sous les mots clés. Sur fond clair, les mots clés restent noirs et le trait seul les distingue.
func drawCaption(_ ctx: CGContext, _ laid: Laid, bg: Background, t: Double) {
    let f = font(laid.size)
    let base = bg == .light ? ink : gray(1)
    let start = bg == .light ? hex(0xC9CCE0) : gray(1, 0.35)
    for w in laid.words {
        let p = span(t, Double(w.index) * wordStep, Double(w.index) * wordStep + wordFade)
        guard p > 0 else { continue }
        let baseline = laid.baselines[w.line] + (1 - easeInOut(p)) * 14
        ctx.saveGState()
        ctx.setAlpha(min(1, p * 2.5) * (1 - p))
        draw(ctx, line(w.text, f, start), x: w.x, baseline: baseline)
        ctx.setAlpha(p)
        draw(ctx, line(w.text, f, base), x: w.x, baseline: baseline)
        ctx.restoreGState()
    }
    let done = Double(laid.words.count - 1) * wordStep + wordFade
    let u = easeInOut(span(t, done + 0.05, done + 0.5))
    guard u > 0 else { return }
    var runs: [(line: Int, x0: Double, x1: Double)] = []
    var previous: Word?
    for w in laid.words where w.key {
        if let p = previous, p.line == w.line, p.index == w.index - 1 { runs[runs.count - 1].x1 = w.x + w.w }
        else { runs.append((w.line, w.x, w.x + w.w)) }
        previous = w
    }
    for (l, x0, x1) in runs {
        let y = Double(H) - (laid.baselines[l] + Double(laid.size) * 0.27)
        ctx.saveGState()
        ctx.setStrokeColor(bg == .light ? underlineLight : gray(1, 0.6))
        ctx.setLineWidth(Double(laid.size) * 0.06)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: x0, y: y))
        ctx.addLine(to: CGPoint(x: x0 + (x1 - x0) * u, y: y))
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: Éléments

func card(_ ctx: CGContext, _ r: CGRect, radius: Double = 24, alpha: Double = 1, scale: Double = 1, angle: Double = 0,
          content: (CGContext) -> Void = { _ in }) {
    guard alpha > 0.001 else { return }
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: r.midX, y: r.midY)
    ctx.rotate(by: angle * .pi / 180)
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: -r.midX, y: -r.midY)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * Double(PX)), blur: 36 * Double(PX), color: cardShadow)
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.setFillColor(gray(1))
    ctx.fillPath()
    ctx.restoreGState()
    content(ctx)
    ctx.restoreGState()
}
func pill(_ ctx: CGContext, _ text: String, center: CGPoint, size: CGFloat, fill: CGColor, stroke: CGColor?, color: CGColor,
          alpha: Double = 1, scale: Double = 1) {
    guard alpha > 0.001 else { return }
    let l = line(text, font(size, .semibold), color)
    let w = width(l) + Double(size) * 1.4, h = Double(size) * 2
    let r = topRect(center.x - w / 2, center.y - h / 2, w, h)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.translateBy(x: r.midX, y: r.midY)
    ctx.scaleBy(x: scale, y: scale)
    ctx.translateBy(x: -r.midX, y: -r.midY)
    let path = CGPath(roundedRect: r, cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)
    ctx.addPath(path)
    ctx.setFillColor(fill)
    ctx.fillPath()
    if let stroke {
        ctx.addPath(path)
        ctx.setStrokeColor(stroke)
        ctx.setLineWidth(2)
        ctx.strokePath()
    }
    draw(ctx, l, x: center.x - width(l) / 2, baseline: center.y + Double(size) * 0.36)
    ctx.restoreGState()
}
func pillWidth(_ text: String, size: CGFloat) -> Double { width(line(text, font(size, .semibold), ink)) + Double(size) * 1.4 }
func drawIcon(_ ctx: CGContext, center: CGPoint, size: Double, alpha: Double = 1, scale: Double = 1) {
    guard alpha > 0.001 else { return }
    let s = size * scale
    let r = topRect(center.x - s / 2, center.y - s / 2, s, s)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.addPath(CGPath(roundedRect: r, cornerWidth: s * 0.2237, cornerHeight: s * 0.2237, transform: nil))
    ctx.clip()
    ctx.interpolationQuality = .high
    ctx.draw(icon, in: r)
    ctx.restoreGState()
}

/// iPhone officiel : l'écran (image de la prise), puis le cadre d'Apple par-dessus, tel quel (ni ombre, ni reflet, ni
/// rotation). Le fondu porte sur l'ensemble. `r` : rectangle du cadre (repère CG).
func drawPhone(_ ctx: CGContext, _ r: CGRect, alpha: Double, image: CGImage?) {
    guard alpha > 0.001 else { return }
    let bezelScale = r.height / Double(bezel.height)
    let s = screenInBezel
    let screen = CGRect(x: r.minX + s.minX * bezelScale, y: r.maxY - (s.minY + s.height) * bezelScale,
                        width: s.width * bezelScale, height: s.height * bezelScale)
    ctx.saveGState()
    ctx.setAlpha(alpha)
    ctx.beginTransparencyLayer(auxiliaryInfo: nil)
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: screen, cornerWidth: screen.width * 0.14, cornerHeight: screen.width * 0.14, transform: nil))
    ctx.clip()
    ctx.setFillColor(hex(0xF2F2F7))
    ctx.fill(screen)
    if let image { ctx.interpolationQuality = .high; ctx.draw(image, in: screen) }
    ctx.restoreGState()
    ctx.interpolationQuality = .high
    ctx.draw(bezel, in: r)
    ctx.endTransparencyLayer()
    ctx.restoreGState()
}

// MARK: Plans sans iPhone

// Plan 1 (accroche) : des bouts de notes et de tâches éparpillés s'empilent dès la première image.
let scraps: [(label: String, text: String, symbol: String, color: Int, at: CGPoint, angle: Double)] = [
    ("Note", "Packing list (final v2)", "note.text", 0xF2A93B, CGPoint(x: 450, y: 700), -4),
    ("Reminder", "Call the dentist??", "bell.fill", 0xEF5B5B, CGPoint(x: 600, y: 860), 3),
    ("Screenshot", "IMG_4821.png", "photo.fill", 0x34A853, CGPoint(x: 460, y: 1020), -2),
    ("Message to myself", "Book the train tickets!", "message.fill", 0x2A8FF2, CGPoint(x: 590, y: 1180), 4),
]
let scrapSymbols = scraps.map { symbol($0.symbol, 30, .white) }
func drawScraps(_ ctx: CGContext, _ t: Double) {
    for (i, m) in scraps.enumerated() {
        let at = i == 0 ? -0.45 : 0.1 + Double(i - 1) * 0.4
        let p = span(t, at, at + 0.45)
        guard p > 0 else { continue }
        let jostle = sin(t * 2.2 + Double(i)) * 4
        let r = topRect(m.at.x - 300, m.at.y - 62 + jostle, 600, 124)
        card(ctx, r, radius: 28, alpha: min(1, p * 2), scale: 0.85 + 0.15 * easeOutBack(p), angle: m.angle) { ctx in
            let c = CGPoint(x: r.minX + 66, y: Double(H) - r.midY)
            ctx.addPath(CGPath(roundedRect: topRect(c.x - 36, c.y - 36, 72, 72), cornerWidth: 18, cornerHeight: 18, transform: nil))
            ctx.setFillColor(hex(m.color))
            ctx.fillPath()
            drawSymbol(ctx, scrapSymbols[i], center: c, h: 34)
            draw(ctx, line(m.label, font(26, .semibold), muted), x: r.minX + 124, baseline: Double(H) - r.maxY + 50)
            draw(ctx, line(m.text, font(36, .semibold), ink), x: r.minX + 124, baseline: Double(H) - r.maxY + 96)
        }
    }
}

// Plan 2 : icône et nom sur l'aplat, la phrase de la marque en dessous (texte du plan).
func drawBrand(_ ctx: CGContext, _ t: Double) {
    let s = span(t, 0, 0.45)
    drawIcon(ctx, center: CGPoint(x: 540, y: 690), size: 210, alpha: min(1, s * 2), scale: 0.6 + 0.4 * easeOutBack(s))
    let r = span(t, 0.25, 0.8)
    guard r > 0 else { return }
    let name = line("Minglezy", font(124), gray(1))
    let x0 = 540 - width(name) / 2
    ctx.saveGState()
    ctx.clip(to: topRect(x0 - 20, 780, (width(name) + 40) * easeInOut(r), 200))
    draw(ctx, name, x: x0 - (1 - easeInOut(r)) * 40, baseline: 925)
    ctx.restoreGState()
}

/// Pastilles centrées sur une ligne, qui entrent l'une après l'autre (sur l'aplat).
func drawPills(_ ctx: CGContext, _ t: Double, _ items: [String], y: Double, start: Double = 0.5) {
    let size: CGFloat = 34, gap = 22.0
    let widths = items.map { pillWidth($0, size: size) }
    var x = 540 - (widths.reduce(0, +) + gap * Double(items.count - 1)) / 2
    for (i, s) in items.enumerated() {
        let p = span(t, start + Double(i) * 0.18, start + 0.35 + Double(i) * 0.18)
        pill(ctx, s, center: CGPoint(x: x + widths[i] / 2, y: y), size: size, fill: gray(1, 0.16), stroke: gray(1, 0.5),
             color: gray(1), alpha: p, scale: 0.8 + 0.2 * easeOutBack(p))
        x += widths[i] + gap
    }
}

func infoCard(_ ctx: CGContext, x: Double, y: Double, w: Double, symbolName: String, tint: Int, title: String, subtitle: String,
              p: Double) {
    guard p > 0 else { return }
    let r = topRect(x, y + (1 - easeInOut(p)) * 24, w, 132)
    card(ctx, r, alpha: min(1, p * 2), scale: 0.92 + 0.08 * easeOutBack(p)) { ctx in
        let c = CGPoint(x: r.minX + 70, y: Double(H) - r.midY)
        ctx.addPath(CGPath(roundedRect: topRect(c.x - 40, c.y - 40, 80, 80), cornerWidth: 20, cornerHeight: 20, transform: nil))
        ctx.setFillColor(hex(tint, 0.14))
        ctx.fillPath()
        drawSymbol(ctx, symbol(symbolName, 30, NSColor(cgColor: hex(tint))!), center: c, h: 40)
        let tl = line(title, font(36, .semibold), ink), sl = line(subtitle, font(26, .regular), muted)
        if r.minX + 134 + max(width(tl), width(sl)) > r.maxX - 16 { print("carte trop étroite : \(title)") }
        draw(ctx, tl, x: r.minX + 134, baseline: Double(H) - r.maxY + 60)
        draw(ctx, sl, x: r.minX + 134, baseline: Double(H) - r.maxY + 100)
    }
}

// Plan 9 : à droite de l'iPhone, le dossier filmé (« Lisbon trip », trois tâches et trois notes) et son ordre (les tâches
// actives en haut, les notes dessous). L'iPhone est déjà à gauche pour rester en place au plan 10.
func drawFolderCards(_ ctx: CGContext, _ t: Double) {
    infoCard(ctx, x: 560, y: 720, w: 370, symbolName: "folder.fill", tint: 0x4F5BD5, title: "Lisbon trip",
             subtitle: "3 tasks, 3 notes", p: span(t, 1.3, 1.7))
    infoCard(ctx, x: 560, y: 880, w: 370, symbolName: "checklist", tint: 0x34A853, title: "Tasks on top",
             subtitle: "Notes below", p: span(t, 1.6, 2.0))
}

// Plan 10 : à droite de l'iPhone, sans le chevaucher, ce que font les calculs de la note filmée, puis la pastille de
// l'abonnement.
func drawCalcCards(_ ctx: CGContext, _ t: Double) {
    infoCard(ctx, x: 560, y: 720, w: 370, symbolName: "equal", tint: 0x4F5BD5, title: "10,200", subtitle: "Results as you type",
             p: span(t, 1.6, 2.0))
    infoCard(ctx, x: 560, y: 880, w: 370, symbolName: "function", tint: 0x9255EC, title: "x = 4", subtitle: "Solve equations",
             p: span(t, 1.9, 2.3))
    let p = span(t, 2.2, 2.6)
    pill(ctx, "Minglezy Plus", center: CGPoint(x: 745, y: 1080), size: 32, fill: accent, stroke: nil, color: gray(1),
         alpha: p, scale: 0.8 + 0.2 * easeOutBack(p))
}

// Plan 12 : carte de fin. Le badge d'Apple est fixe (ni animé, ni modifié) : il paraît d'un coup, avec une marge libre d'un
// quart de sa hauteur au moins. Aucune adresse de site, le badge est le seul appel. Tout tient dans la zone sûre.
func drawEndCard(_ ctx: CGContext, _ t: Double) {
    let p = span(t, 0.1, 0.6)
    drawIcon(ctx, center: CGPoint(x: 540, y: 540), size: 200, alpha: min(1, p * 2), scale: 0.8 + 0.2 * easeOutBack(p))
    let q = span(t, 0.35, 0.75)
    ctx.saveGState()
    ctx.setAlpha(q)
    let name = line("Minglezy", font(110), gray(1))
    draw(ctx, name, x: 540 - width(name) / 2, baseline: 780 + (1 - easeInOut(q)) * 14)
    for (k, row) in ["Write first.", "Organize later."].enumerated() {
        let l = line(row, font(54, .medium), gray(1, 0.92))
        draw(ctx, l, x: 540 - width(l) / 2, baseline: 875 + Double(k) * 66 + (1 - easeInOut(q)) * 14)
    }
    ctx.restoreGState()
    let s = span(t, 0.65, 1.05)
    ctx.saveGState()
    ctx.setAlpha(s)
    let a = line("Free on iPhone", font(62, .bold), gray(1))
    draw(ctx, a, x: 540 - width(a) / 2, baseline: 1100)
    ctx.restoreGState()
    if t >= 1.15 {
        let w = badgeH * Double(badge.width) / Double(badge.height)
        ctx.interpolationQuality = .high
        ctx.draw(badge, in: topRect(540 - w / 2, 1165, w, badgeH))
    }
}

// MARK: Prise

/// La prise du simulateur : recording.mp4, recstart.txt, markers.txt et frames.tsv (Scripts/short/film.py).
final class SimTake {
    let asset: AVURLAsset
    let track: AVAssetTrack
    let markers: [String: Double]
    let active: [(Double, Double)]
    var reader: SegmentReader?

    init?(_ dir: URL) {
        guard FileManager.default.fileExists(atPath: dir.appendingPathComponent("recording.mp4").path) else { return nil }
        asset = AVURLAsset(url: dir.appendingPathComponent("recording.mp4"))
        track = asset.tracks(withMediaType: .video).first!
        let start = Double(try! String(contentsOf: dir.appendingPathComponent("recstart.txt"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines))!
        var m: [String: Double] = [:]
        for l in (try? String(contentsOf: dir.appendingPathComponent("markers.txt"), encoding: .utf8))?.split(separator: "\n") ?? [] {
            let f = l.split(separator: "\t")
            guard f.count >= 2, let t = Double(f[0]) else { continue }
            if m[String(f[1])] == nil { m[String(f[1])] = t - start }
        }
        markers = m
        var spans: [(Double, Double)] = []
        for l in try! String(contentsOf: dir.appendingPathComponent("frames.tsv"), encoding: .utf8).split(separator: "\n") {
            let f = l.split(separator: "\t")
            // 20 points changés au moins : une lettre tapée en change de 25 à 50, le clignotement du curseur une douzaine.
            // À 40 (Kivoform), la frappe passait pour un temps mort et filait huit fois trop vite, par à-coups.
            guard f.count == 3, let t = Double(f[0]), let changed = Int(f[2]), changed >= 20 else { continue }
            if let last = spans.last, t - 0.1 <= last.1 { spans[spans.count - 1].1 = t + 0.25 } else { spans.append((t - 0.1, t + 0.25)) }
        }
        active = spans
    }
    func isActive(_ t: Double) -> Bool { active.contains { $0.0 <= t && t <= $0.1 } }
    func frame(at t: Double, fresh: Bool) -> CGImage? {
        if fresh || reader == nil || reader!.lastAsked > t + 1e-6 { reader = SegmentReader(self, from: t) }
        return reader!.frame(at: t)
    }
}

/// Lecture des images dans l'ordre (dernière image affichée à l'instant demandé).
final class SegmentReader {
    let reader: AVAssetReader
    let output: AVAssetReaderTrackOutput
    var current: (t: Double, image: CGImage)?
    var pending: CMSampleBuffer?
    var lastAsked = -1.0

    init(_ take: SimTake, from: Double) {
        reader = try! AVAssetReader(asset: take.asset)
        output = AVAssetReaderTrackOutput(track: take.track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        output.alwaysCopiesSampleData = false
        reader.timeRange = CMTimeRange(start: CMTime(seconds: max(0, from - 12), preferredTimescale: 600), end: .positiveInfinity)
        reader.add(output)
        reader.startReading()
    }
    private func nextBuffer() -> CMSampleBuffer? {
        if let p = pending { pending = nil; return p }
        return output.copyNextSampleBuffer()
    }
    /// L'image à l'écran à l'instant `t` : la dernière dont l'horodatage est passé. simctl n'écrit une image que quand
    /// l'écran change, et peut rester plus d'une seconde sans en écrire : l'image suivante attend son heure (dans `pending`),
    /// sans quoi le film sauterait en avance pendant ces silences puis se figerait. Avant la première image du morceau lu,
    /// c'est elle qui sert.
    func frame(at t: Double) -> CGImage? {
        lastAsked = t
        while let buf = nextBuffer() {
            let pts = CMSampleBufferGetPresentationTimeStamp(buf).seconds
            guard CMSampleBufferGetImageBuffer(buf) != nil else { continue }
            if pts > t, current != nil { pending = buf; break }
            var img: CGImage?
            VTCreateCGImageFromCVPixelBuffer(CMSampleBufferGetImageBuffer(buf)!, options: nil, imageOut: &img)
            current = (pts, img!)
            if pts > t { break }
        }
        return current?.image
    }
}

let take = SimTake(URL(fileURLWithPath: takePath))
if take == nil { print("prise absente : \(takePath) (python3 Scripts/short/film.py \(takePath))") }

/// Morceau de prise montré dans une fenêtre de temps du plan (temps local, depuis le début de sa transition d'entrée).
/// Les mouvements passent à vitesse réelle, les moments immobiles sont raccourcis jusqu'à remplir la fenêtre ; si cela ne
/// suffit pas, tout accélère. Une prise plus courte reste sur sa dernière image. La dernière image (le résultat du geste)
/// reste `hold` secondes avant la transition de sortie.
let hold = 0.3
final class Clip {
    let source: SimTake
    let start: Double                  // repère de début, en temps de la prise
    let samples: [(u: Double, t: Double)]
    init?(from: String, to: String, window: (Double, Double), label: String) {
        guard let src = take, let a = src.markers[from], let b = src.markers[to] else {
            print("\(label) : repères \(from) ou \(to) absents de la prise"); return nil
        }
        source = src
        start = a
        let visible = window.1 - window.0 - 0.3 - hold
        let step = 1.0 / 120
        var activeTime = 0.0, idleTime = 0.0
        var t = a
        while t < b { if src.isActive(t) { activeTime += step } else { idleTime += step }; t += step }
        let idle = idleTime > 0 ? min(1, max(0.12, (visible - activeTime) / idleTime)) : 1
        let speed = max(1, (activeTime + idleTime * idle) / visible)
        var s: [(u: Double, t: Double)] = [(window.0, a)]
        var u = window.0
        t = a
        while t < b {
            u += step * (src.isActive(t) ? 1 : idle) / speed
            t += step
            s.append((u, min(t, b)))
        }
        samples = s
        print(String(format: "%@ : %.1f s de prise (%.1f s de mouvement) pour %.1f s, immobile ×%.2f, vitesse ×%.2f",
                     label, b - a, activeTime, visible, idle, speed))
    }
    func sourceTime(_ u: Double) -> Double {
        guard let first = samples.first, u > first.u else { return samples.first?.t ?? 0 }
        var lo = 0, hi = samples.count - 1
        if u >= samples[hi].u { return samples[hi].t }
        while hi - lo > 1 { let mid = (lo + hi) / 2; if samples[mid].u <= u { lo = mid } else { hi = mid } }
        let a = samples[lo], b = samples[hi]
        return a.t + (b.t - a.t) * (u - a.u) / max(1e-9, b.u - a.u)
    }
    func image(_ u: Double) -> CGImage? { source.frame(at: sourceTime(u), fresh: stills != nil) }
}

// MARK: Storyboard (docs/video/short/script.md)
// Textes visibles : ni deux-points, ni tiret, ni point-virgule (règle du projet).

let starts: [Double] = [0, 2.5, 5, 9.5, 13.5, 17.5, 21.5, 25.5, 28.5, 32, 36.5, 38.5]
let total = 43.5
/// Fin d'un plan en temps local (début de sa transition d'entrée = 0), transition de sortie comprise.
func planLength(_ i: Int) -> Double {
    let s = i == 0 ? 0 : starts[i] - win
    let e = i + 1 < starts.count ? starts[i + 1] + win : total
    return e - s
}

let center = phoneRect(cx: 540, top: 480), left = phoneRect(cx: 300, top: 480)
var plans: [Plan] = [
    Plan(n: 1, start: starts[0], bg: .light, entry: .none,
         caption: Caption(markup: "Notes and tasks|*all over the place?*", size: 86, centerY: 360, delay: -0.28),
         extra: { ctx, t in drawScraps(ctx, t) }, arc: CGPoint(x: 940, y: 1760)),
    Plan(n: 2, start: starts[1], bg: .brand, entry: .arch(fromRight: true),
         caption: Caption(markup: "Write first.|*Organize later.*", size: 66, centerY: 1085, delay: 0.3),
         extra: { ctx, t in drawBrand(ctx, t) }),
    Plan(n: 3, start: starts[2], bg: .light, entry: .arch(fromRight: false), phone: center,
         caption: Caption(markup: "Just start|*writing*", size: 92), arc: CGPoint(x: 160, y: 1800)),
    Plan(n: 4, start: starts[3], bg: .light, entry: .fade, phone: center,
         caption: Caption(markup: "Turn ideas|into *tasks*", size: 92), arc: CGPoint(x: 940, y: 1780)),
    Plan(n: 5, start: starts[4], bg: .light, entry: .fade, phone: center,
         caption: Caption(markup: "Tasks and events|in *one calendar*", size: 86), arc: CGPoint(x: 140, y: 1760)),
    Plan(n: 6, start: starts[5], bg: .light, entry: .fade, phone: center,
         caption: Caption(markup: "Photos, scans|and *PDFs*", size: 92), arc: CGPoint(x: 960, y: 1800)),
    Plan(n: 7, start: starts[6], bg: .light, entry: .fade, phone: center,
         caption: Caption(markup: "Find anything,|*even offline*", size: 88), arc: CGPoint(x: 160, y: 1780)),
    Plan(n: 8, start: starts[7], bg: .brand, entry: .arch(fromRight: true),
         caption: Caption(markup: "No account.|*Syncs with iCloud.*", size: 96, centerY: 850),
         extra: { ctx, t in drawPills(ctx, t, ["Works offline", "15 languages", "Dark mode"], y: 1090) }),
    Plan(n: 9, start: starts[8], bg: .light, entry: .arch(fromRight: false), phone: left,
         caption: Caption(markup: "Keep it tidy|with *folders*", size: 92), extra: { ctx, t in drawFolderCards(ctx, t) },
         arc: CGPoint(x: 960, y: 1760)),
    Plan(n: 10, start: starts[9], bg: .light, entry: .fade, phone: left,
         caption: Caption(markup: "Calculate|in your *notes*", size: 92), extra: { ctx, t in drawCalcCards(ctx, t) },
         arc: CGPoint(x: 150, y: 1800)),
    Plan(n: 11, start: starts[10], bg: .brand, entry: .arch(fromRight: true),
         caption: Caption(markup: "Free to start.|*No ads.*|*No tracking.*", size: 110, centerY: 860)),
    Plan(n: 12, start: starts[11], bg: .brand, entry: .fade, extra: { ctx, t in drawEndCard(ctx, t) }),
]
let laidOut: [Int: Laid] = Dictionary(uniqueKeysWithValues: plans.compactMap { p in p.caption.map { (p.n, layout($0)) } })

/// Opacité de l'iPhone. Autour d'une arche, il entre en fondu une fois l'arche passée et sort en fondu avant elle (elle ne
/// balaie jamais un iPhone). Autour d'un fondu enchaîné, c'est le fondu du plan entier qui le fait paraître ou disparaître :
/// sans attente, sinon l'image restait plus d'une seconde sans iPhone quand il change de place (plans 9 et 10).
func keeps(_ a: Int, _ b: Int) -> Bool {
    guard plans[a].phone != nil, plans[a].phone == plans[b].phone, case .fade = plans[b].entry else { return false }
    return true
}
func isArch(_ e: Entry) -> Bool { if case .arch = e { return true } else { return false } }
func phoneAlpha(_ i: Int, _ t: Double) -> Double {
    let plan = plans[i]
    var a = 1.0
    if isArch(plan.entry) { a = smooth(span(t, 2 * win + 0.05, 2 * win + 0.45)) }
    if i + 1 < plans.count, isArch(plans[i + 1].entry) {
        let end = plans[i + 1].start - plan.start
        a *= 1 - smooth(span(t, end - 0.4, end))
    }
    return a
}

/// Plans filmés : repère de début et de fin dans la prise. Quand l'iPhone reste en place d'un plan au suivant, la prise
/// continue sans attendre (les deux morceaux se touchent, le fondu enchaîné passe d'une image à la même image).
let filmed: [Int: (String, String)] = [
    2: ("write", "tasks"), 3: ("tasks", "calendar"), 4: ("calendar", "attachments"), 5: ("attachments", "search"),
    6: ("search", "folders"), 8: ("folders", "calculate"), 9: ("calculate", "end"),
]
let phoneClips: [Int: Clip] = Dictionary(uniqueKeysWithValues: filmed.compactMap { i, m in
    let enter = isArch(plans[i].entry) ? 2 * win + 0.05 : 0.0
    return Clip(from: m.0, to: m.1, window: (enter, planLength(i)), label: "plan \(i + 1)").map { (i, $0) }
})

// MARK: Rendu

func drawBackground(_ ctx: CGContext, _ plan: Plan, _ t: Double) {
    switch plan.bg {
    case .light:
        ctx.setFillColor(gray(1))
        ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
        let c = CGPoint(x: plan.arc.x + sin(t * 0.35) * 18, y: Double(H) - plan.arc.y + cos(t * 0.3) * 14)
        let r = 900.0
        ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        ctx.setFillColor(soft)
        ctx.fillPath()
    case .brand:
        let g = CGGradient(colorsSpace: rgb, colors: brandStops as CFArray, locations: [0, 0.55, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        let c = CGPoint(x: 920 + sin(t * 0.3) * 20, y: -60.0)
        ctx.addEllipse(in: CGRect(x: c.x - 640, y: c.y - 640, width: 1280, height: 1280))
        ctx.setFillColor(gray(1, 0.06))
        ctx.fillPath()
    }
}

func textDelay(_ plan: Plan) -> Double {
    switch plan.entry {
    case .arch: return 2 * win + 0.05
    case .fade: return win + 0.1
    case .none: return 0
    }
}

func drawPlan(_ ctx: CGContext, _ i: Int, _ t: Double) {
    let plan = plans[i]
    drawBackground(ctx, plan, t)
    if let r = plan.phone {
        let alpha = phoneAlpha(i, t)
        drawPhone(ctx, r, alpha: alpha, image: alpha > 0.001 ? phoneClips[i]?.image(t) : nil)
    }
    plan.extra?(ctx, t - textDelay(plan))
    if let laid = laidOut[plan.n] { drawCaption(ctx, laid, bg: plan.bg, t: t - textDelay(plan) - (plan.caption?.delay ?? 0)) }
}

func local(_ i: Int, _ t: Double) -> Double { i == 0 ? t : t - (plans[i].start - win) }

func render(_ t: Double, into ctx: CGContext) {
    var i = 0
    while i + 1 < plans.count, t >= plans[i + 1].start - win { i += 1 }
    let entering = i > 0 && t < plans[i].start + win
    if !entering { drawPlan(ctx, i, local(i, t)); return }
    drawPlan(ctx, i - 1, local(i - 1, t))
    let p = span(t, plans[i].start - win, plans[i].start + win)
    ctx.saveGState()
    switch plans[i].entry {
    case .none: break
    case .fade:
        ctx.setAlpha(smooth(p))
        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        drawPlan(ctx, i, local(i, t))
        ctx.endTransparencyLayer()
    case .arch(let fromRight):
        let corner = CGPoint(x: fromRight ? Double(W) + 120 : -120, y: -160)
        let r = easeInOut(p) * (hypot(Double(W) + 240, Double(H) + 160) + 40)
        ctx.addEllipse(in: CGRect(x: corner.x - r, y: corner.y - r, width: 2 * r, height: 2 * r))
        ctx.clip()
        drawPlan(ctx, i, local(i, t))
    }
    ctx.restoreGState()
}

/// Calque de contrôle (images fixes seulement) : bandes hors de la zone sûre en rouge translucide.
func drawSafeOverlay(_ ctx: CGContext) {
    ctx.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 0.18))
    ctx.fill(topRect(0, 0, Double(W), safe.minY))
    ctx.fill(topRect(0, safe.maxY, Double(W), Double(H) - safe.maxY))
    ctx.fill(topRect(0, safe.minY, safe.minX, safe.height))
    ctx.fill(topRect(safe.maxX, safe.minY, Double(W) - safe.maxX, safe.height))
}

func makeContext(_ data: UnsafeMutableRawPointer?, bytesPerRow: Int, scale: Int = PX) -> CGContext {
    let ctx = CGContext(data: data, width: W * scale, height: H * scale, bitsPerComponent: 8, bytesPerRow: bytesPerRow, space: rgb, bitmapInfo: bitmapInfo)!
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    ctx.setShouldSmoothFonts(false)
    ctx.interpolationQuality = .high
    return ctx
}
func writePNG(_ img: CGImage, _ url: URL) {
    try! NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])!.write(to: url)
}

// Couverture verticale (2160 x 3840) dans le style de celle de Kivoform : dégradé de la marque avec halos, logo et nom en
// haut, titre en gras serré (lignes blanches puis jaune #FFD966), deux iPhone officiels droits et entiers (le calendrier et la
// galerie des notes, tirés de la prise). Le titre et les iPhone tiennent dans la partie 3:4 centrale et dans la zone sûre.
// Écrit <nom>.png et <nom>.jpg. Usage  --cover <couverture.png> [--headline "WRITE|FIRST.|ORGANIZE|LATER."]
if let outPath = option("--cover") {
    let ctx = makeContext(nil, bytesPerRow: 0)
    let g = CGGradient(colorsSpace: rgb, colors: brandStops as CFArray, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: H), end: CGPoint(x: W, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    func glow(_ x: Double, _ y: Double, _ r: Double, _ c: CGColor) {
        let rg = CGGradient(colorsSpace: rgb, colors: [c, c.copy(alpha: 0)!] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(rg, startCenter: CGPoint(x: x, y: Double(H) - y), startRadius: 0, endCenter: CGPoint(x: x, y: Double(H) - y), endRadius: r, options: [])
    }
    glow(260, 420, 760, gray(1, 0.14))
    glow(120, 1780, 760, hex(0x2A2FA8, 0.40))
    glow(980, 260, 640, hex(0xB89CFF, 0.20))

    drawIcon(ctx, center: CGPoint(x: 134, y: 330), size: 96)
    draw(ctx, line("Minglezy", font(62, .bold), gray(1)), x: 200, baseline: 352)

    let headlineRows = (option("--headline") ?? "WRITE|FIRST.|ORGANIZE|LATER.").split(separator: "|").map(String.init)
    let whiteLines = option("--white-lines").flatMap { Int($0) } ?? 2
    let widest = headlineRows.map { width(line($0, font(150, .black), gray(1), kern: -4)) }.max() ?? 1
    let hsize = CGFloat(min(132, 132 * 760 / widest))
    let headline = font(hsize, .black)
    let capH = Double(hsize) * 0.72, step = Double(hsize) * 0.953
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -6 * Double(PX)), blur: 22 * Double(PX), color: hex(0x1A1466, 0.40))
    for (i, row) in headlineRows.enumerated() {
        let l = line(row, headline, i < whiteLines ? gray(1) : hex(0xFFD966), kern: -4)
        print("titre", row, "taille", Int(hsize), "largeur", Int(width(l)))
        draw(ctx, l, x: 80, baseline: 450 + capH + step * Double(i))
    }
    ctx.restoreGState()

    if let take, let gallery = take.markers["write"], let calendar = take.markers["attachments"] {
        drawPhone(ctx, phoneRect(cx: 330, top: 1010, h: 640), alpha: 1, image: take.frame(at: calendar - 0.05, fresh: true))
        drawPhone(ctx, phoneRect(cx: 720, top: 960, h: 700), alpha: 1, image: take.frame(at: gallery, fresh: true))
    }

    let img = ctx.makeImage()!
    writePNG(img, URL(fileURLWithPath: outPath))
    let jpg = NSBitmapImageRep(cgImage: img).representation(using: .jpeg, properties: [.compressionFactor: 0.9])!
    try! jpg.write(to: URL(fileURLWithPath: outPath).deletingPathExtension().appendingPathExtension("jpg"))
    print("écrit \(outPath) \(img.width) x \(img.height), jpg \(jpg.count / 1024) Ko")
    exit(0)
}

if let stills {
    for s in stills {
        let ctx = makeContext(nil, bytesPerRow: 0)
        render(s, into: ctx)
        if args.contains("--safe") { drawSafeOverlay(ctx) }
        let url = outURL.deletingPathExtension().appendingPathExtension(String(format: "%05.2f.png", s))
        writePNG(ctx.makeImage()!, url)
        print("écrit \(url.path)")
    }
    exit(0)
}

// MARK: Écriture

try? FileManager.default.removeItem(at: outURL)
let VW = W * PX, VH = H * PX
let writer = try! AVAssetWriter(outputURL: outURL, fileType: .mp4)
let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: [
    AVVideoCodecKey: AVVideoCodecType.h264,
    AVVideoWidthKey: VW,
    AVVideoHeightKey: VH,
    AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
    ],
    AVVideoCompressionPropertiesKey: [
        // YouTube recommande 35 à 45 Mbit/s pour la 4K SDR à 24 i/s. Avec un débit moyen imposé, l'encodeur d'Apple descend
        // à 5 Mbit/s sur ces images simples : qualité constante élevée, plafonnée à 60 Mbit/s.
        AVVideoQualityKey: 0.95,
        AVVideoAverageBitRateKey: 60_000_000,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoExpectedSourceFrameRateKey: FPS,
        AVVideoMaxKeyFrameIntervalKey: FPS,
        AVVideoAllowFrameReorderingKey: true,
    ],
])
videoInput.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoInput, sourcePixelBufferAttributes: [
    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
    kCVPixelBufferWidthKey as String: VW,
    kCVPixelBufferHeightKey as String: VH,
])
let sampleRate = 48_000
let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: [
    AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: sampleRate, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000,
])
audioInput.expectsMediaDataInRealTime = false
writer.add(videoInput)
writer.add(audioInput)
writer.startWriting()
writer.startSession(atSourceTime: .zero)

let frameCount = Int(total * Double(FPS))
var asbd = AudioStreamBasicDescription(mSampleRate: Double(sampleRate), mFormatID: kAudioFormatLinearPCM,
                                       mFormatFlags: kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
                                       mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
                                       mChannelsPerFrame: 2, mBitsPerChannel: 16, mReserved: 0)
var audioFormat: CMAudioFormatDescription?
CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0,
                               magicCookie: nil, extensions: nil, formatDescriptionOut: &audioFormat)
let totalSamples = frameCount * sampleRate / FPS
var writtenSamples = 0
/// Piste muette : la musique est ajoutée à la publication, ou la voix off enregistrée par-dessus.
func appendSilenceChunk() {
    let n = min(4800, totalSamples - writtenSamples)
    var block: CMBlockBuffer?
    CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: n * 4, blockAllocator: nil,
                                       customBlockSource: nil, offsetToData: 0, dataLength: n * 4,
                                       flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block)
    CMBlockBufferFillDataBytes(with: 0, blockBuffer: block!, offsetIntoDestination: 0, dataLength: n * 4)
    var sb: CMSampleBuffer?
    CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block!, formatDescription: audioFormat!,
                                                         sampleCount: n, presentationTimeStamp: CMTime(value: CMTimeValue(writtenSamples), timescale: CMTimeScale(sampleRate)),
                                                         packetDescriptions: nil, sampleBufferOut: &sb)
    audioInput.append(sb!)
    writtenSamples += n
}

func renderFrame(_ n: Int) {
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    CVPixelBufferLockBaseAddress(pb!, [])
    let ctx = makeContext(CVPixelBufferGetBaseAddress(pb!), bytesPerRow: CVPixelBufferGetBytesPerRow(pb!))
    render(Double(n) / Double(FPS), into: ctx)
    CVPixelBufferUnlockBaseAddress(pb!, [])
    adaptor.append(pb!, withPresentationTime: CMTime(value: CMTimeValue(n), timescale: CMTimeScale(FPS)))
    if n % (FPS * 5) == 0 { print("image \(n) / \(frameCount)") }
}

let group = DispatchGroup()
group.enter()
group.enter()
var nextFrame = 0
var videoDone = false, audioDone = false
videoInput.requestMediaDataWhenReady(on: DispatchQueue(label: "video")) {
    while videoInput.isReadyForMoreMediaData, !videoDone {
        if nextFrame >= frameCount { videoDone = true; videoInput.markAsFinished(); group.leave(); return }
        autoreleasepool { renderFrame(nextFrame) }
        nextFrame += 1
    }
}
audioInput.requestMediaDataWhenReady(on: DispatchQueue(label: "audio")) {
    while audioInput.isReadyForMoreMediaData, !audioDone {
        if writtenSamples >= totalSamples { audioDone = true; audioInput.markAsFinished(); group.leave(); return }
        appendSilenceChunk()
    }
}
group.wait()
writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frameCount), timescale: CMTimeScale(FPS)))
let done = DispatchSemaphore(value: 0)
writer.finishWriting { done.signal() }
done.wait()
if writer.status != .completed { print("échec \(String(describing: writer.error))"); exit(1) }
print("écrit \(outURL.path)")
