import MinglezyCore
import UIKit

/// La carte d'une pièce jointe : un aperçu ou un symbole, un titre et un détail. Un toucher l'ouvre, sauf un son qu'il lance.
final class CardView: UIView, UIContextMenuInteractionDelegate {
    private let attachment: CardAttachment
    private let previewView = UIImageView()
    private let symbolView = UIImageView()
    private let badgeView = UIImageView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .bar)
    private let clip: AudioClip?

    private var kind: NoteBlock.Kind { attachment.block.kind }
    /// Un dessin sur l'iPhone : le papier seul, sans légende, avec un fin contour.
    private var isBareDrawing: Bool { CardMetrics.isBareDrawing(attachment.block, isUnavailable: attachment.content.isUnavailable) }
    /// Un dessin absent n'a pas d'aperçu : il prend la ligne des autres fichiers.
    private var isWide: Bool { CardMetrics.isWide(kind) && !(kind == .drawing && attachment.content.isUnavailable) }

    init(attachment: CardAttachment) {
        self.attachment = attachment
        if attachment.block.kind == .audio, let id = attachment.block.attachmentId, let url = attachment.media.audioURL(id) {
            clip = AudioClip(url: url)
        } else {
            clip = nil
        }
        super.init(frame: .zero)
        backgroundColor = .secondarySystemBackground
        layer.cornerRadius = 12
        layer.cornerCurve = .continuous
        clipsToBounds = true
        setUpSubviews()
        setUpInteraction()
        if isBareDrawing {
            // Le papier suit le mode de la note, comme l'image du dessin (D139).
            backgroundColor = .systemBackground
            layer.borderWidth = 1
            titleLabel.isHidden = true
            subtitleLabel.isHidden = true
        }

        clip?.onUpdate = { [weak self] in self?.refreshPlayback() }
        refreshPlayback()
        loadThumbnailIfNeeded()
    }

    private func setUpSubviews() {
        let content = attachment.content
        // Un dessin se voit en entier, sur son papier blanc (décision D86). Le reste remplit l'aperçu.
        previewView.contentMode = kind == .drawing ? .scaleAspectFit : .scaleAspectFill
        previewView.clipsToBounds = true
        previewView.backgroundColor = kind == .drawing ? .systemBackground : .tertiarySystemFill
        previewView.isHidden = !isWide

        symbolView.contentMode = .center
        symbolView.tintColor = content.isUnavailable ? .secondaryLabel : .tintColor
        // Quand une feuille s'ouvre par-dessus (transcription, aperçu), iOS grise la teinte de ce qui est dessous : le bouton de lecture
        // et l'icône du fichier gardent leur couleur.
        symbolView.tintAdjustmentMode = .normal
        symbolView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: isWide ? 36 : 26, weight: .regular)

        badgeView.contentMode = .center
        badgeView.tintColor = kind == .place ? .systemRed : .white
        badgeView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: kind == .place ? 30 : 44, weight: .regular)
        badgeView.layer.shadowColor = UIColor.black.cgColor
        badgeView.layer.shadowOpacity = 0.4
        badgeView.layer.shadowRadius = 6
        badgeView.layer.shadowOffset = .zero
        badgeView.isHidden = true

        titleLabel.font = CardMetrics.titleFont
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.lineBreakMode = .byTruncatingMiddle
        titleLabel.textColor = content.isUnavailable ? .secondaryLabel : .label
        subtitleLabel.font = CardMetrics.subtitleFont
        subtitleLabel.adjustsFontForContentSizeCategory = true
        subtitleLabel.textColor = .secondaryLabel
        subtitleLabel.lineBreakMode = .byTruncatingTail

        progressView.progress = 0
        progressView.isHidden = clip == nil

        for view in [previewView, symbolView, badgeView, titleLabel, subtitleLabel, progressView] { addSubview(view) }
        apply(content)

        // Seuls la vidéo et le lieu ont un badge. Un dessin et un graphique montrent leur aperçu seul.
        if (kind == .video || kind == .place), !content.isUnavailable {
            badgeView.isHidden = false
            badgeView.image = UIImage(systemName: kind == .video ? "play.circle.fill" : "mappin.circle.fill")
        }
        if let cached = attachment.thumbnail { showThumbnail(cached) }
    }

    private func setUpInteraction() {
        addInteraction(UIContextMenuInteraction(delegate: self))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))

        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityIdentifier = "note.attachment.\(kind.rawValue)"
        accessibilityCustomActions = [
            UIAccessibilityCustomAction(name: String(localized: "Supprimer", bundle: .module)) { [weak self] _ in
                guard let self else { return false }
                self.attachment.onDelete?(self.attachment)
                return true
            }
        ]
        updateAccessibility()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) n'est pas utilisé")
    }

    private func apply(_ content: AttachmentCardContent) {
        titleLabel.text = content.title
        subtitleLabel.text = content.subtitle
        symbolView.image = UIImage(systemName: content.isUnavailable ? "exclamationmark.triangle" : content.symbol)
    }

    private func updateAccessibility() {
        let content = attachment.content
        let detail = clip != nil ? timeText() : content.subtitle
        accessibilityLabel = [content.title, detail].filter { !$0.isEmpty }.joined(separator: ", ")
        accessibilityHint =
            kind == .audio
            ? String(localized: "Touche deux fois pour lire ou mettre en pause.", bundle: .module)
            : (content.isUnavailable ? nil : String(localized: "Touche deux fois pour ouvrir.", bundle: .module))
    }

    // MARK: - Aperçu

    private func loadThumbnailIfNeeded() {
        let block = attachment.block
        guard attachment.thumbnail == nil, !attachment.content.isUnavailable, kind != .audio, kind != .link else { return }
        let media = attachment.media
        Task { @MainActor [weak self] in
            guard let image = await media.thumbnail(block) else { return }
            self?.attachment.thumbnail = image
            self?.showThumbnail(image)
        }
    }

    private func showThumbnail(_ image: UIImage) {
        if isWide {
            previewView.image = image
            symbolView.isHidden = true
        } else {
            // Sur une ligne, l'aperçu prend la place du symbole, en petit carré arrondi.
            // Une page entière tient dans le carré (rogner au centre n'en montrerait que du blanc).
            symbolView.image = image
            symbolView.contentMode = .scaleAspectFit
            symbolView.clipsToBounds = true
            symbolView.layer.cornerRadius = 6
            symbolView.layer.cornerCurve = .continuous
        }
    }

    // MARK: - Son

    private func timeText() -> String {
        guard let clip else { return "" }
        let total = Self.format(clip.duration)
        return clip.isPlaying || clip.currentTime > 0 ? "\(Self.format(clip.currentTime)) / \(total)" : total
    }

    private func refreshPlayback() {
        guard let clip else { return }
        symbolView.image = UIImage(systemName: clip.isPlaying ? "pause.circle.fill" : "play.circle.fill")
        symbolView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 38, weight: .regular)
        subtitleLabel.text = timeText()
        progressView.progress = clip.duration > 0 ? Float(clip.currentTime / clip.duration) : 0
        updateAccessibility()
    }

    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - Gestes

    @objc private func tapped() {
        if kind == .audio {
            clip?.toggle()
        } else if !attachment.content.isUnavailable {
            attachment.onOpen?(attachment.block)
        }
    }

    func contextMenuInteraction(
        _ interaction: UIContextMenuInteraction,
        configurationForMenuAtLocation location: CGPoint
    ) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            var actions: [UIMenuElement] = []
            if self.kind != .audio, !self.attachment.content.isUnavailable {
                actions.append(
                    UIAction(title: String(localized: "Ouvrir", bundle: .module), image: UIImage(systemName: "arrow.up.forward.square")) {
                        [weak self] _ in
                        guard let self else { return }
                        self.attachment.onOpen?(self.attachment.block)
                    }
                )
            }
            if self.kind == .audio, !self.attachment.content.isUnavailable, self.attachment.canTranscribe(),
                let transcribe = self.attachment.onTranscribe
            {
                actions.append(
                    UIAction(
                        title: String(localized: "Transcription", bundle: .module),
                        image: UIImage(systemName: "text.quote")
                    ) { [weak self] _ in
                        guard let self else { return }
                        transcribe(self.attachment.block)
                    }
                )
            }
            if self.kind == .audio, self.attachment.canRename(), let rename = self.attachment.onRename {
                actions.append(
                    UIAction(title: String(localized: "Renommer", bundle: .module), image: UIImage(systemName: "pencil")) {
                        [weak self] _ in
                        guard let self else { return }
                        rename(self.attachment.block)
                    }
                )
            }
            if self.kind == .link, let address = self.attachment.block.url {
                actions.append(
                    UIAction(title: String(localized: "Copier le lien", bundle: .module), image: UIImage(systemName: "doc.on.doc")) { _ in
                        UIPasteboard.general.string = address
                    }
                )
            }
            actions.append(
                UIAction(
                    title: String(localized: "Supprimer", bundle: .module),
                    image: UIImage(systemName: "trash"),
                    attributes: .destructive
                ) { [weak self] _ in
                    guard let self else { return }
                    self.attachment.onDelete?(self.attachment)
                }
            )
            return UIMenu(children: actions)
        }
    }

    // MARK: - Mise en page

    override func layoutSubviews() {
        super.layoutSubviews()
        let inset = CardMetrics.inset
        let width = bounds.width
        if isBareDrawing {
            // Le papier remplit toute la carte. Le contour suit le mode clair ou sombre de la note.
            previewView.frame = bounds
            symbolView.frame = bounds
            badgeView.frame = .zero
            layer.borderColor = UIColor.separator.resolvedColor(with: traitCollection).cgColor
            progressView.frame = .zero
            return
        }
        if isWide {
            let preview = CardMetrics.previewHeight(kind: kind, width: width)
            previewView.frame = CGRect(x: 0, y: 0, width: width, height: preview)
            symbolView.frame = previewView.frame
            badgeView.frame = previewView.frame
            let titleHeight = ceil(CardMetrics.titleFont.lineHeight)
            titleLabel.frame = CGRect(x: inset, y: preview + inset, width: width - inset * 2, height: titleHeight)
            subtitleLabel.frame = CGRect(
                x: inset,
                y: titleLabel.frame.maxY,
                width: width - inset * 2,
                height: ceil(CardMetrics.subtitleFont.lineHeight)
            )
        } else {
            let side = min(bounds.height - inset * 2, 56)
            symbolView.frame = CGRect(x: inset, y: (bounds.height - side) / 2, width: side, height: side)
            let textX = symbolView.frame.maxX + inset
            let titleHeight = ceil(CardMetrics.titleFont.lineHeight)
            let subtitleHeight = ceil(CardMetrics.subtitleFont.lineHeight)
            let top = (bounds.height - titleHeight - subtitleHeight) / 2
            titleLabel.frame = CGRect(x: textX, y: top, width: max(0, width - textX - inset), height: titleHeight)
            subtitleLabel.frame = CGRect(x: textX, y: top + titleHeight, width: max(0, width - textX - inset), height: subtitleHeight)
        }
        progressView.frame = CGRect(x: 0, y: bounds.height - 3, width: width, height: 3)
    }
}
