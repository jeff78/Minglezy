import MinglezyCore
import UIKit

/// Ce que l'éditeur montre d'une pièce jointe autre qu'une image (décision D84).
public struct AttachmentCardContent: Sendable, Equatable {
    public var title: String
    public var subtitle: String
    /// Le nom du symbole montré à défaut d'aperçu.
    public var symbol: String
    /// Vrai quand le fichier n'est pas sur cet iPhone, par exemple parce qu'il était trop gros pour iCloud.
    public var isUnavailable: Bool

    public init(title: String, subtitle: String = "", symbol: String, isUnavailable: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.symbol = symbol
        self.isUnavailable = isUnavailable
    }
}

/// Ce dont l'éditeur a besoin pour montrer les pièces jointes. Il ne connaît ni la base ni les fichiers : l'écran les lui prête.
public struct EditorMedia: @unchecked Sendable {
    /// Le titre, le détail et le symbole d'une pièce jointe. Appelé à l'affichage, il doit rester léger.
    public var card: (NoteBlock) -> AttachmentCardContent
    /// L'aperçu d'une vidéo, d'un PDF ou d'un lieu. Peut prendre du temps : l'éditeur montre un symbole en attendant.
    public var thumbnail: (NoteBlock) async -> UIImage?
    /// Le fichier d'un son, `nil` s'il manque.
    public var audioURL: (UUID) -> URL?

    public init(
        card: @escaping (NoteBlock) -> AttachmentCardContent,
        thumbnail: @escaping (NoteBlock) async -> UIImage?,
        audioURL: @escaping (UUID) -> URL?
    ) {
        self.card = card
        self.thumbnail = thumbnail
        self.audioURL = audioURL
    }

    /// Sans rien à prêter : chaque pièce jointe n'a que son nom.
    public static let none = EditorMedia(
        card: { AttachmentCardContent(title: $0.text, symbol: "paperclip") },
        thumbnail: { _ in nil },
        audioURL: { _ in nil }
    )
}

/// Une vidéo, un son, un fichier, un lien, un lieu ou un dessin, inséré comme un caractère seul dans son propre paragraphe.
final class CardAttachment: NSTextAttachment {
    let block: NoteBlock
    let content: AttachmentCardContent
    let media: EditorMedia
    /// L'aperçu, gardé quand il a été chargé : TextKit recrée la vue en faisant défiler la note.
    var thumbnail: UIImage?
    var onOpen: ((NoteBlock) -> Void)?
    var onDelete: ((CardAttachment) -> Void)?
    /// Appelé par « Transcription » du menu d'un son (décision D119). `canTranscribe` dit si le menu la propose : pas pour une note verrouillée.
    var onTranscribe: ((NoteBlock) -> Void)?
    var canTranscribe: () -> Bool = { false }
    /// Appelé par « Renommer » du menu d'un son. `canRename` dit si le menu le propose : pas pour une note en lecture seule.
    var onRename: ((NoteBlock) -> Void)?
    var canRename: () -> Bool = { false }

    init(block: NoteBlock, media: EditorMedia) {
        self.block = block
        self.media = media
        content = media.card(block)
        super.init(data: nil, ofType: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    override func viewProvider(
        for parentView: UIView?,
        location: any NSTextLocation,
        textContainer: NSTextContainer?
    ) -> NSTextAttachmentViewProvider? {
        CardViewProvider(
            textAttachment: self,
            parentView: parentView,
            textLayoutManager: textContainer?.textLayoutManager,
            location: location
        )
    }
}

/// Les mesures des cartes. Une vidéo, un lieu et un dessin montrent un grand aperçu, le reste tient sur une ligne.
@MainActor
enum CardMetrics {
    static let inset: CGFloat = 12

    static var titleFont: UIFont { .preferredFont(forTextStyle: .headline) }
    static var subtitleFont: UIFont { .preferredFont(forTextStyle: .footnote) }

    static func isWide(_ kind: NoteBlock.Kind) -> Bool {
        kind == .video || kind == .place || kind == .drawing || kind == .graph
    }

    static var textHeight: CGFloat {
        ceil(titleFont.lineHeight + subtitleFont.lineHeight)
    }

    static var compactHeight: CGFloat {
        max(64, textHeight + inset * 2)
    }

    static func previewHeight(width: CGFloat) -> CGFloat {
        min(220, (width * 9 / 16).rounded())
    }

    /// Un dessin a besoin de plus de hauteur qu'une vidéo : il est presque carré.
    static func previewHeight(kind: NoteBlock.Kind, width: CGFloat) -> CGFloat {
        switch kind {
        case .drawing: min(280, (width * 3 / 4).rounded())
        case .graph: min(260, (width * 0.6).rounded())
        default: previewHeight(width: width)
        }
    }

    static func height(kind: NoteBlock.Kind, width: CGFloat) -> CGFloat {
        isWide(kind) ? previewHeight(kind: kind, width: width) + textHeight + inset * 2 : compactHeight
    }

    /// La hauteur d'un dessin : celle de son papier à la largeur de la carte, sans trop court ni trop haut (décision D89).
    /// Sans sa taille (un dessin plus ancien), la forme presque carrée d'avant.
    static let drawingHeightRange: ClosedRange<CGFloat> = 96...400

    static func drawingHeight(of block: NoteBlock, width: CGFloat) -> CGFloat {
        guard let paperWidth = block.width, let paperHeight = block.height, paperWidth > 0, paperHeight > 0 else {
            return previewHeight(kind: .drawing, width: width)
        }
        let natural = (width * CGFloat(paperHeight) / CGFloat(paperWidth)).rounded()
        return min(max(natural, drawingHeightRange.lowerBound), drawingHeightRange.upperBound)
    }

    /// Un dessin qu'on a sur l'iPhone n'est que son papier, sans légende : seule une carte « absente » garde du texte.
    static func isBareDrawing(_ block: NoteBlock, isUnavailable: Bool) -> Bool {
        block.kind == .drawing && !isUnavailable
    }

    /// La hauteur de la carte d'un bloc. Pour un dessin : celle de son papier, ou une ligne s'il manque sur cet iPhone.
    static func height(of block: NoteBlock, isUnavailable: Bool, width: CGFloat) -> CGFloat {
        guard block.kind == .drawing else { return height(kind: block.kind, width: width) }
        return isUnavailable ? compactHeight : drawingHeight(of: block, width: width)
    }
}

final class CardViewProvider: NSTextAttachmentViewProvider {
    override init(
        textAttachment: NSTextAttachment,
        parentView: UIView?,
        textLayoutManager: NSTextLayoutManager?,
        location: any NSTextLocation
    ) {
        super.init(textAttachment: textAttachment, parentView: parentView, textLayoutManager: textLayoutManager, location: location)
        tracksTextAttachmentViewBounds = true
    }

    override func loadView() {
        // TextKit demande la vue sur le fil principal, mais sans le dire à Swift.
        guard let card = textAttachment as? CardAttachment else { return }
        nonisolated(unsafe) let unsafeCard = card
        view = MainActor.assumeIsolated { CardView(attachment: unsafeCard) }
    }

    override func attachmentBounds(
        for attributes: [NSAttributedString.Key: Any],
        location: any NSTextLocation,
        textContainer: NSTextContainer?,
        proposedLineFragment: CGRect,
        position: CGPoint
    ) -> CGRect {
        guard let card = textAttachment as? CardAttachment else { return .zero }
        let width = max(proposedLineFragment.width, 1)
        let block = card.block
        let isUnavailable = card.content.isUnavailable
        let height = MainActor.assumeIsolated { CardMetrics.height(of: block, isUnavailable: isUnavailable, width: width) }
        return CGRect(x: 0, y: 0, width: width, height: height)
    }
}
