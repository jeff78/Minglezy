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
    /// Vrai quand on peut annuler, puis rétablir, la dernière modification du contenu.
    public private(set) var canUndo = false
    public private(set) var canRedo = false
    /// Vrai quand le contenu a le clavier : annuler et rétablir s'affichent alors en haut de l'écran (D134).
    public private(set) var isEditing = false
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

    /// Vrai quand un « = » ou un « ? » tapé à la fin d'un calcul écrit son résultat. Les calculs sont réservés à Minglezy Plus
    /// (décision D129) : faux, le signe reste ce qu'on a tapé et `onCalculationBlocked` est appelé. Les résultats déjà écrits dans
    /// la note se recalculent toujours.
    public var allowsNewCalculations = true {
        didSet { engine?.allowsNewCalculations = allowsNewCalculations }
    }
    /// Appelé quand un calcul aurait écrit son résultat, mais que `allowsNewCalculations` est faux.
    @ObservationIgnored public var onCalculationBlocked: (() -> Void)?

    /// Écrit le résultat de la ligne du curseur si elle finit par « = » ou « ? ». Après un abonnement, le calcul refusé s'écrit.
    public func completeCalculationAtCaret() {
        engine?.completeCalculationAtCaret()
    }

    /// Insère la mention « @Nom » au curseur, à la place du « @ » qu'on vient de taper.
    public func insertMention(id: String, name: String) {
        engine?.insertMention(id: id, name: name)
    }

    /// Appelé par « Transcription » dans le menu d'un son (décision D119), avec le bloc du son. À laisser `nil` pour une
    /// note verrouillée : le menu ne propose alors pas la transcription. Peut être posé après l'affichage de la note.
    @ObservationIgnored public var onTranscribeAttachment: ((NoteBlock) -> Void)? {
        didSet { engine?.onTranscribeAttachment = onTranscribeAttachment }
    }

    /// Appelé par « Renommer » dans le menu d'un son, avec le bloc du son. À laisser `nil` pour une note en lecture seule.
    @ObservationIgnored public var onRenameAttachment: ((NoteBlock) -> Void)? {
        didSet { engine?.onRenameAttachment = onRenameAttachment }
    }

    /// Donne ce nom au son qui porte cet identifiant. La note est enregistrée par l'appelant, rien n'entre dans l'historique d'annulation.
    public func renameAttachment(id: UUID, to name: String) {
        engine?.reloadAttachments(id: id) { $0.text = name }
    }

    /// Insère ces lignes, un paragraphe chacune, juste après le son qui porte cet identifiant. Sans effet si le son n'est plus dans la note.
    public func insertParagraphs(after attachmentId: UUID, lines: [String]) {
        guard var blocks = currentBlocks(), let index = blocks.firstIndex(where: { $0.attachmentId == attachmentId }) else { return }
        let inserted = lines.map { NoteBlock(kind: .paragraph, text: $0) }
        guard !inserted.isEmpty else { return }
        blocks.insert(contentsOf: inserted, at: index + 1)
        engine?.reloadKeepingCaret(blocks)
        onChange?()
    }

    /// Appelé quand l'utilisateur tape « >> » au début d'un mot : l'écran propose les notes à lier (décision D119).
    @ObservationIgnored public var onRequestNoteLink: (() -> Void)? {
        didSet { engine?.onRequestNoteLink = onRequestNoteLink }
    }
    /// Appelé quand l'utilisateur touche un lien vers une note, avec l'identifiant de cette note.
    @ObservationIgnored public var onOpenNoteLink: ((UUID) -> Void)? {
        didSet { engine?.onOpenNoteLink = onOpenNoteLink }
    }

    /// Insère un lien vers la note au curseur, à la place du « >> » qu'on vient de taper.
    public func insertNoteLink(id: UUID, title: String) {
        engine?.insertNoteLink(id: id, title: title)
    }

    /// Les notes visées par un lien dans le texte, sans doublon.
    public func noteLinkIds() -> [UUID] {
        engine?.noteLinkIds() ?? []
    }

    /// Dit à l'éditeur ce que devient la note visée par chaque lien : le titre qu'il affiche, ou le gris d'une note introuvable.
    public func setNoteLinkStates(_ states: [UUID: NoteLinkState]) {
        pendingNoteLinkStates = states
        engine?.setNoteLinkStates(states)
    }
    @ObservationIgnored private var pendingNoteLinkStates: [UUID: NoteLinkState] = [:]

    public init() {}

    /// Remplace le contenu par `blocks`. En lecture seule, tout est remplacé. Dans une note qu'on édite, seul un contenu déjà fusionné avec
    /// la frappe en cours doit arriver ici (`keepingCaret`) : le curseur et le défilement restent où ils sont.
    /// Rend faux si le contenu n'a pas pu être mis : pendant une saisie composée (japonais, chinois, coréen, dictée), l'éditeur
    /// ne remplace rien. L'appelant garde alors la version reçue pour la fusionner au prochain enregistrement (D147).
    @discardableResult
    public func reload(_ blocks: [NoteBlock], keepingCaret: Bool = false) -> Bool {
        if keepingCaret {
            return engine?.reloadKeepingCaret(blocks) ?? false
        } else if isReadOnly {
            engine?.load(blocks)
        }
        return true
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

    /// Change la fonction d'un graphique déjà dans la note (décision D119).
    public func reloadGraph(id: UUID, text: String) {
        engine?.reloadAttachments(id: id) { $0.text = text }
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

    public func undo() {
        engine?.undo()
    }

    public func redo() {
        engine?.redo()
    }

    func attach(_ engine: BlockEditorEngine) {
        self.engine = engine
        engine.onChange = { [weak self] in self?.onChange?() }
        engine.onEmptyChange = { [weak self] isEmpty in
            if self?.isEmpty != isEmpty { self?.isEmpty = isEmpty }
        }
        engine.onUndoStateChange = { [weak self] canUndo, canRedo in
            if self?.canUndo != canUndo { self?.canUndo = canUndo }
            if self?.canRedo != canRedo { self?.canRedo = canRedo }
        }
        engine.onEditingChange = { [weak self] isEditing in
            if self?.isEditing != isEditing { self?.isEditing = isEditing }
        }
        engine.onRequestImage = { [weak self] in self?.onRequestImage?() }
        engine.onOpenAttachment = { [weak self] block in self?.onOpenAttachment?(block) }
        engine.onCaretLinkedTaskChange = { [weak self] taskId in
            if self?.caretLinkedTaskId != taskId { self?.caretLinkedTaskId = taskId }
        }
        engine.onLinkedCheckboxToggle = { [weak self] taskId, done in self?.onLinkedCheckboxToggled?(taskId, done) }
        engine.canMention = canMention
        engine.onRequestMention = { [weak self] in self?.onRequestMention?() }
        engine.allowsNewCalculations = allowsNewCalculations
        engine.onCalculationBlocked = { [weak self] in self?.onCalculationBlocked?() }
        engine.onTranscribeAttachment = onTranscribeAttachment
        engine.onRenameAttachment = onRenameAttachment
        engine.onRequestNoteLink = onRequestNoteLink
        engine.onOpenNoteLink = onOpenNoteLink
        engine.noteLinkStates = pendingNoteLinkStates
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
