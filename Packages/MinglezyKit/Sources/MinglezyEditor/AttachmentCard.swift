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
        kind == .video || kind == .place || kind == .drawing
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
        kind == .drawing ? min(280, (width * 3 / 4).rounded()) : previewHeight(width: width)
    }

    static func height(kind: NoteBlock.Kind, width: CGFloat) -> CGFloat {
        isWide(kind) ? previewHeight(kind: kind, width: width) + textHeight + inset * 2 : compactHeight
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
        let kind = card.block.kind
        let height = MainActor.assumeIsolated { CardMetrics.height(kind: kind, width: width) }
        return CGRect(x: 0, y: 0, width: width, height: height)
    }
}
