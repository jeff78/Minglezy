import MinglezyCore
import UIKit

/// Met une note en page pour un PDF A4 (décision D119). Une mise en page faite pour le papier, pas la copie de l'écran :
/// texte noir sur fond blanc quelle que soit l'apparence de l'app, tailles fixes, pages coupées entre deux lignes.
///
/// Les titres, listes, citations, blocs de texte, tableaux, images et dessins sont rendus. Une vidéo, un son, un fichier, un lien
/// ou un lieu devient une ligne avec son nom, sans aperçu.
@MainActor
public enum NotePDF {
    /// - Parameters:
    ///   - media: de quoi nommer les pièces jointes autres que les images (le titre et le détail de leur carte).
    ///   - image: l'image d'un bloc image ou dessin, `nil` si son fichier manque.
    ///   - taskIsDone: l'état d'une tâche liée à une case, qui fait foi sur l'état enregistré dans la note (décision D58).
    public static func render(
        title: String,
        blocks: [NoteBlock],
        media: EditorMedia = .none,
        image: (NoteBlock) -> UIImage?,
        taskIsDone: (UUID) -> Bool? = { _ in nil }
    ) -> Data {
        let page = CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: title,
            kCGPDFContextCreator as String: "Minglezy",
        ]
        return UIGraphicsPDFRenderer(bounds: page, format: format).pdfData { context in
            var composer = PDFComposer(context: context, page: page)
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanTitle.isEmpty {
                composer.drawText(PDFStyle.attributed(cleanTitle, kind: .title))
                composer.space(10)
            }
            var numbered = 0
            var previous: NoteBlock.Kind?
            for block in blocks {
                numbered = block.kind == .numbered ? numbered + 1 : 0
                composer.space(PDFStyle.spaceBefore(block.kind, after: previous))
                composer.draw(block, number: numbered, media: media, image: image, taskIsDone: taskIsDone)
                composer.space(PDFStyle.spaceAfter(block.kind))
                previous = block.kind
            }
        }
    }
}

/// Polices et couleurs du PDF : fixes, en clair, sans rapport avec la taille de texte choisie dans les réglages.
@MainActor
enum PDFStyle {
    static let ink = UIColor.black
    static let secondary = UIColor(white: 0.4, alpha: 1)
    static let panel = UIColor(white: 0.94, alpha: 1)
    static let rule = UIColor(white: 0.75, alpha: 1)
    static let light = UITraitCollection(userInterfaceStyle: .light)
    /// Largeur réservée à la puce, au numéro ou à la case.
    static let markerWidth: CGFloat = 20

    static func baseFont(for kind: NoteBlock.Kind) -> UIFont {
        switch kind {
        case .title: .systemFont(ofSize: 24, weight: .bold)
        case .heading: .systemFont(ofSize: 18, weight: .bold)
        case .subheading: .systemFont(ofSize: 14, weight: .bold)
        case .monospaced: .monospacedSystemFont(ofSize: 10, weight: .regular)
        default: .systemFont(ofSize: 11)
        }
    }

    static func font(for kind: NoteBlock.Kind, style: NoteBlock.Style) -> UIFont {
        let base = baseFont(for: kind)
        var traits = base.fontDescriptor.symbolicTraits
        if style.contains(.bold) { traits.insert(.traitBold) }
        if style.contains(.italic) { traits.insert(.traitItalic) }
        guard traits != base.fontDescriptor.symbolicTraits, let descriptor = base.fontDescriptor.withSymbolicTraits(traits) else {
            return base
        }
        return UIFont(descriptor: descriptor, size: 0)
    }

    static func color(_ color: NoteBlock.TextColor) -> UIColor {
        BlockStyle.uiColor(for: color).resolvedColor(with: light)
    }

    /// Le texte d'un bloc avec sa mise en forme. `prefix` est la puce, le numéro ou la case, suivi d'une tabulation.
    static func attributed(
        _ text: String,
        kind: NoteBlock.Kind,
        spans: [NoteBlock.Span] = [],
        alignment: NoteBlock.Alignment = .leading,
        prefix: String? = nil,
        color: UIColor = ink
    ) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        switch alignment {
        case .leading: style.alignment = .natural
        case .center: style.alignment = .center
        case .trailing: style.alignment = .right
        case .justified: style.alignment = .justified
        }
        let head = prefix.map { $0 + "\t" } ?? ""
        if prefix != nil {
            style.firstLineHeadIndent = 0
            style.headIndent = markerWidth
            style.tabStops = [NSTextTab(textAlignment: .left, location: markerWidth)]
        }
        let result = NSMutableAttributedString(
            string: head + text,
            attributes: [.font: font(for: kind, style: []), .foregroundColor: color, .paragraphStyle: style]
        )
        let offset = (head as NSString).length
        let length = (text as NSString).length
        for span in NoteBlock.cleaned(spans, textLength: length) {
            let range = NSRange(location: offset + span.location, length: span.length)
            guard NSMaxRange(range) <= result.length else { continue }
            result.addAttribute(.font, value: font(for: kind, style: span.style), range: range)
            let line = NSUnderlineStyle.single.rawValue
            if span.style.contains(.underline) { result.addAttribute(.underlineStyle, value: line, range: range) }
            if span.style.contains(.strikethrough) { result.addAttribute(.strikethroughStyle, value: line, range: range) }
            if let spanColor = span.color { result.addAttribute(.foregroundColor, value: Self.color(spanColor), range: range) }
            // Un lien vers une autre note : bleu et souligné, comme à l'écran.
            if span.noteLink != nil {
                result.addAttribute(.foregroundColor, value: UIColor.systemBlue.resolvedColor(with: light), range: range)
                result.addAttribute(.underlineStyle, value: line, range: range)
            }
        }
        return result
    }

    static func spaceBefore(_ kind: NoteBlock.Kind, after previous: NoteBlock.Kind?) -> CGFloat {
        guard previous != nil else { return 0 }
        switch kind {
        case .title: return 12
        case .heading: return 8
        case .subheading: return 4
        default: return 0
        }
    }

    static func spaceAfter(_ kind: NoteBlock.Kind) -> CGFloat {
        switch kind {
        case .bullet, .numbered, .checkbox, .quote, .monospaced: 3
        default: 7
        }
    }
}

/// Place les blocs sur les pages, de haut en bas, en ouvrant une page quand il n'y a plus de place.
@MainActor
struct PDFComposer {
    let context: UIGraphicsPDFRendererContext
    let page: CGRect
    let margin: CGFloat = 48
    var cursor: CGFloat = 0

    var width: CGFloat { page.width - margin * 2 }
    var bottom: CGFloat { page.height - margin }

    init(context: UIGraphicsPDFRendererContext, page: CGRect) {
        self.context = context
        self.page = page
        newPage()
    }

    mutating func newPage() {
        context.beginPage()
        cursor = margin
    }

    /// Une page neuve si `height` ne tient pas dans ce qui reste. Rien si on est déjà en haut d'une page.
    mutating func ensure(_ height: CGFloat) {
        if cursor + height > bottom, cursor > margin { newPage() }
    }

    /// Un espace entre deux blocs. Il n'ouvre pas de page et disparaît en haut d'une page.
    mutating func space(_ height: CGFloat) {
        if cursor > margin { cursor = min(cursor + height, bottom) }
    }

    mutating func draw(
        _ block: NoteBlock,
        number: Int,
        media: EditorMedia,
        image: (NoteBlock) -> UIImage?,
        taskIsDone: (UUID) -> Bool?
    ) {
        switch block.kind {
        case .paragraph, .title, .heading, .subheading:
            guard !block.text.isEmpty else { return space(8) }
            drawText(PDFStyle.attributed(block.text, kind: block.kind, spans: block.spans, alignment: block.alignment))
        case .bullet, .numbered, .checkbox:
            drawListItem(block, number: number, taskIsDone: taskIsDone)
        case .quote:
            drawText(
                PDFStyle.attributed(block.text, kind: .quote, spans: block.spans, alignment: block.alignment, color: PDFStyle.secondary),
                indent: 14,
                decoration: .bar
            )
        case .monospaced:
            drawText(PDFStyle.attributed(block.text, kind: .monospaced, spans: block.spans), indent: 8, decoration: .panel)
        case .table:
            drawTable(block)
        case .image, .drawing, .graph:
            if let picture = image(block) { drawImage(picture) } else { drawCard(block, media: media) }
        case .video, .audio, .file, .link, .place:
            drawCard(block, media: media)
        }
    }

    /// Une puce, un numéro ou une case, suivi du texte avec un retrait.
    private mutating func drawListItem(_ block: NoteBlock, number: Int, taskIsDone: (UUID) -> Bool?) {
        var prefix = "•"
        var color = PDFStyle.ink
        if block.kind == .numbered {
            prefix = "\(number)."
        } else if block.kind == .checkbox {
            let done = block.taskId.flatMap(taskIsDone) ?? block.isChecked
            prefix = done ? "☑" : "☐"
            if done { color = PDFStyle.secondary }
        }
        drawText(
            PDFStyle.attributed(block.text, kind: block.kind, spans: block.spans, alignment: block.alignment, prefix: prefix, color: color)
        )
    }

    enum Decoration { case none, bar, panel }

    /// Dessine un texte à la suite, sur autant de pages qu'il en faut. Une page ne coupe jamais une ligne en deux.
    mutating func drawText(_ text: NSAttributedString, indent: CGFloat = 0, decoration: Decoration = .none) {
        var rest = text
        let padding: CGFloat = decoration == .panel ? 4 : 0
        while rest.length > 0 {
            let storage = NSTextStorage(attributedString: rest)
            let layout = NSLayoutManager()
            storage.addLayoutManager(layout)
            let container = NSTextContainer(size: CGSize(width: width - indent - padding, height: max(bottom - cursor - padding * 2, 1)))
            container.lineFragmentPadding = 0
            layout.addTextContainer(container)
            var glyphs = layout.glyphRange(for: container)
            if glyphs.length == 0 {
                // Rien ne tient ici : une page neuve, ou, si on y est déjà, une ligne plus haute que la page, dessinée en entier.
                if cursor > margin {
                    newPage()
                    continue
                }
                container.size = CGSize(width: container.size.width, height: .greatestFiniteMagnitude)
                glyphs = layout.glyphRange(for: container)
            }
            let used = layout.usedRect(for: container)
            // TextKit place toujours une première ligne, même quand elle ne tient pas : elle sortirait de la page.
            if cursor > margin, cursor + used.height + padding * 2 > bottom + 0.5 {
                newPage()
                continue
            }
            let origin = CGPoint(x: margin + indent, y: cursor + padding)
            switch decoration {
            case .none:
                break
            case .bar:
                PDFStyle.rule.setFill()
                UIRectFill(CGRect(x: margin + 2, y: cursor, width: 2, height: used.height))
            case .panel:
                PDFStyle.panel.setFill()
                UIBezierPath(
                    roundedRect: CGRect(x: margin, y: cursor, width: width, height: used.height + padding * 2),
                    cornerRadius: 4
                ).fill()
            }
            layout.drawBackground(forGlyphRange: glyphs, at: origin)
            layout.drawGlyphs(forGlyphRange: glyphs, at: origin)
            cursor += used.height + padding * 2
            let end = NSMaxRange(layout.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil))
            guard end < rest.length else { break }
            rest = rest.attributedSubstring(from: NSRange(location: end, length: rest.length - end))
            newPage()
        }
    }

    /// Une image à la largeur de la page au plus, sans l'agrandir, et jamais plus haute que 480 points.
    mutating func drawImage(_ picture: UIImage) {
        let size = picture.size
        guard size.width > 0, size.height > 0 else { return }
        let scale = min(1, width / size.width, 480 / size.height)
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        ensure(target.height)
        picture.draw(in: CGRect(origin: CGPoint(x: margin, y: cursor), size: target))
        cursor += target.height
    }

    /// Une ligne pour une pièce jointe sans aperçu : son symbole, son nom, son détail.
    mutating func drawCard(_ block: NoteBlock, media: EditorMedia) {
        let content = media.card(block)
        let height: CGFloat = 40
        ensure(height)
        let box = CGRect(x: margin, y: cursor, width: width, height: height)
        PDFStyle.panel.setFill()
        UIBezierPath(roundedRect: box, cornerRadius: 6).fill()
        // Le pictogramme est d'abord dessiné dans une image : un symbole dessiné directement dans un PDF sort en carré.
        let configuration = UIImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        if let symbol = UIImage(systemName: content.symbol, withConfiguration: configuration)?
            .withTintColor(PDFStyle.secondary, renderingMode: .alwaysOriginal)
        {
            let scale = min(1, 22 / max(symbol.size.width, symbol.size.height))
            let side = CGSize(width: symbol.size.width * scale, height: symbol.size.height * scale)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            let flat = UIGraphicsImageRenderer(size: side, format: format).image { _ in
                symbol.draw(in: CGRect(origin: .zero, size: side))
            }
            let origin = CGPoint(x: box.minX + 10 + (22 - side.width) / 2, y: box.midY - side.height / 2)
            flat.draw(in: CGRect(origin: origin, size: side))
        }
        let truncation = NSMutableParagraphStyle()
        truncation.lineBreakMode = .byTruncatingTail
        let title = NSAttributedString(
            string: content.title,
            attributes: [
                .font: UIFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: PDFStyle.ink, .paragraphStyle: truncation,
            ]
        )
        let subtitle = NSAttributedString(
            string: content.subtitle,
            attributes: [.font: UIFont.systemFont(ofSize: 9), .foregroundColor: PDFStyle.secondary, .paragraphStyle: truncation]
        )
        let textX = box.minX + 42
        let textWidth = box.width - 52
        if content.subtitle.isEmpty {
            title.draw(in: CGRect(x: textX, y: box.midY - 7, width: textWidth, height: 14))
        } else {
            title.draw(in: CGRect(x: textX, y: box.minY + 7, width: textWidth, height: 14))
            subtitle.draw(in: CGRect(x: textX, y: box.minY + 22, width: textWidth, height: 12))
        }
        cursor += height
    }

    /// Un tableau en grille, colonnes de même largeur. Une ligne n'est jamais coupée entre deux pages.
    mutating func drawTable(_ block: NoteBlock) {
        let rows = block.cells
        let columns = rows.map(\.count).max() ?? 0
        guard columns > 0 else { return }
        let columnWidth = width / CGFloat(columns)
        let padding: CGFloat = 5
        for (rowIndex, row) in rows.enumerated() {
            let texts: [NSAttributedString] = (0..<columns).map { column in
                let text = column < row.count ? row[column] : ""
                let spans = block.cellSpans.indices.contains(rowIndex) && block.cellSpans[rowIndex].indices.contains(column)
                    ? block.cellSpans[rowIndex][column] : []
                return PDFStyle.attributed(text, kind: .paragraph, spans: spans)
            }
            let textWidth = columnWidth - padding * 2
            let unlimited = CGSize(width: textWidth, height: .greatestFiniteMagnitude)
            let heights = texts.map { ceil($0.boundingRect(with: unlimited, options: .usesLineFragmentOrigin, context: nil).height) }
            let rowHeight = min((heights.max() ?? 0) + padding * 2, bottom - margin)
            ensure(rowHeight)
            for (column, text) in texts.enumerated() {
                let cell = CGRect(x: margin + CGFloat(column) * columnWidth, y: cursor, width: columnWidth, height: rowHeight)
                PDFStyle.rule.setStroke()
                let border = UIBezierPath(rect: cell)
                border.lineWidth = 0.5
                border.stroke()
                text.draw(
                    with: CGRect(x: cell.minX + padding, y: cell.minY + padding, width: textWidth, height: rowHeight - padding * 2),
                    options: .usesLineFragmentOrigin,
                    context: nil
                )
            }
            cursor += rowHeight
        }
    }
}
