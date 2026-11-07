import MinglezyCore
import Observation
import SwiftUI
import UIKit

/// Pont entre l'éditeur UIKit et SwiftUI : lit le contenu et envoie les commandes.
@MainActor
@Observable
public final class EditorController {
    /// Vrai tant que le texte est vide, pour afficher une invite.
    public private(set) var isEmpty = true
    /// La tâche liée à la case où se trouve le curseur, `nil` ailleurs.
    public private(set) var caretLinkedTaskId: UUID?
    /// Appelé à chaque modification du contenu.
    @ObservationIgnored public var onChange: (() -> Void)?
    /// Appelé quand l'utilisateur appuie sur le bouton image du clavier.
    @ObservationIgnored public var onRequestImage: (() -> Void)?
    /// Appelé quand l'utilisateur touche une image, une vidéo, un fichier, un lien, un lieu ou un dessin pour l'ouvrir.
    @ObservationIgnored public var onOpenAttachment: ((NoteBlock) -> Void)?
    /// Appelé quand l'utilisateur coche ou décoche une case liée à une tâche : l'identifiant de la tâche et le nouvel état.
    @ObservationIgnored public var onLinkedCheckboxToggled: ((UUID, Bool) -> Void)?
    @ObservationIgnored private weak var engine: BlockEditorEngine?

    /// Vrai pour une note en lecture seule (partage, décision D113) : le clavier ne s'ouvre pas et rien ne se saisit.
    /// À fixer avant l'affichage de l'éditeur.
    public var isReadOnly = false {
        didSet { engine?.isReadOnly = isReadOnly }
    }

    /// Les paragraphes que d'autres ont modifiés depuis qu'on a vu la note, à surligner (décision D113, jalon 4).
    public private(set) var highlights: Set<String> = []

    /// Surligne ces paragraphes. L'affichage seul change : la note n'est pas modifiée.
    public func setHighlights(_ texts: Set<String>) {
        guard texts != highlights else { return }
        highlights = texts
        engine?.highlightTexts = texts
        engine?.applyHighlights()
    }

    /// Les personnes qu'on peut mentionner dans cette note : taper « @ » les propose (décision D113, jalon 5).
    public var canMention = false {
        didSet { engine?.canMention = canMention }
    }
    /// Appelé quand l'utilisateur tape « @ » au début d'un mot et que des personnes sont proposables.
    @ObservationIgnored public var onRequestMention: (() -> Void)?

    /// Insère la mention « @Nom » au curseur, à la place du « @ » qu'on vient de taper.
    public func insertMention(id: String, name: String) {
        engine?.insertMention(id: id, name: name)
    }

    public init() {}

    /// Remplace le contenu par `blocks`. En lecture seule, tout est remplacé. Dans une note qu'on édite, seul un contenu déjà fusionné avec
    /// la frappe en cours doit arriver ici (`keepingCaret`) : le curseur et le défilement restent où ils sont.
    public func reload(_ blocks: [NoteBlock], keepingCaret: Bool = false) {
        if keepingCaret {
            engine?.reloadKeepingCaret(blocks)
        } else if isReadOnly {
            engine?.load(blocks)
        }
    }

    /// Le contenu actuel, ou `nil` si l'éditeur n'est plus à l'écran.
    public func currentBlocks() -> [NoteBlock]? {
        engine?.currentBlocks()
    }

    public func insertImage(id: UUID, image: UIImage) {
        engine?.insertImage(id: id, image: image)
    }

    /// Insère une vidéo, un son, un fichier, un lien, un lieu ou un dessin à la suite du paragraphe où se trouve le curseur.
    public func insertAttachment(_ block: NoteBlock) {
        engine?.insertAttachment(block)
    }

    /// Refait l'affichage des cartes d'une pièce jointe dont le fichier a changé, par exemple un dessin qu'on vient de reprendre.
    public func reloadAttachment(id: UUID) {
        engine?.reloadAttachments(id: id)
    }

    /// Refait la carte d'un dessin qu'on vient de reprendre, avec la nouvelle taille de son papier (`nil` pour un dessin vide).
    public func reloadDrawing(id: UUID, width: Int?, height: Int?) {
        engine?.reloadAttachments(id: id) { block in
            block.width = width
            block.height = height
        }
    }

    /// Ouvre la lecture de texte par l'appareil photo : le texte repéré est inséré au curseur, comme une frappe.
    public func scanText() {
        guard let textView = engine?.textView else { return }
        textView.becomeFirstResponder()
        textView.captureTextFromCamera(nil)
    }

    /// Insère un tableau vide à la suite du paragraphe où se trouve le curseur.
    public func insertTable() {
        engine?.insertTable()
    }

    /// Met les cases liées dans l'état de leur tâche (vrai si elle est faite), sans modifier la note.
    public func applyLinkedTasks(_ states: [UUID: Bool]) {
        engine?.applyLinkedTasks(states)
    }

    public func focus() {
        engine?.focus()
    }

    func attach(_ engine: BlockEditorEngine) {
        self.engine = engine
        engine.onChange = { [weak self] in self?.onChange?() }
        engine.onEmptyChange = { [weak self] isEmpty in
            if self?.isEmpty != isEmpty { self?.isEmpty = isEmpty }
        }
        engine.onRequestImage = { [weak self] in self?.onRequestImage?() }
        engine.onOpenAttachment = { [weak self] block in self?.onOpenAttachment?(block) }
        engine.onCaretLinkedTaskChange = { [weak self] taskId in
            if self?.caretLinkedTaskId != taskId { self?.caretLinkedTaskId = taskId }
        }
        engine.onLinkedCheckboxToggle = { [weak self] taskId, done in self?.onLinkedCheckboxToggled?(taskId, done) }
        engine.canMention = canMention
        engine.onRequestMention = { [weak self] in self?.onRequestMention?() }
        isEmpty = engine.textView.textStorage.length == 0
    }
}

/// L'éditeur de notes, utilisable dans SwiftUI. Le contenu initial est chargé une seule fois.
public struct BlockEditor: UIViewRepresentable {
    private let blocks: [NoteBlock]
    private let controller: EditorController
    private let imageProvider: (UUID) -> UIImage?
    private let media: EditorMedia
    private let autofocus: Bool

    public init(
        blocks: [NoteBlock],
        controller: EditorController,
        autofocus: Bool = false,
        media: EditorMedia = .none,
        imageProvider: @escaping (UUID) -> UIImage?
    ) {
        self.blocks = blocks
        self.controller = controller
        self.autofocus = autofocus
        self.imageProvider = imageProvider
        self.media = media
    }

    public func makeCoordinator() -> Coordinator {
        Coordinator(imageProvider: imageProvider, media: media)
    }

    public func makeUIView(context: Context) -> BlockTextView {
        let engine = context.coordinator.engine
        engine.isReadOnly = controller.isReadOnly
        engine.highlightTexts = controller.highlights
        engine.load(blocks)
        controller.attach(engine)
        engine.textView.focusOnAppear = autofocus
        return engine.textView
    }

    public func updateUIView(_ uiView: BlockTextView, context: Context) {}

    @MainActor
    public final class Coordinator {
        let engine: BlockEditorEngine

        init(imageProvider: @escaping (UUID) -> UIImage?, media: EditorMedia) {
            engine = BlockEditorEngine(imageProvider: imageProvider, media: media)
        }
    }
}
