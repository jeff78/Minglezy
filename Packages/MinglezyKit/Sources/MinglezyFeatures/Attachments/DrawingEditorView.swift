import MinglezyCore
import Observation
import PencilKit
import SwiftUI
import UIKit

/// Ce qu'ouvre l'éditeur de dessin : un nouveau dessin, ou un dessin déjà dans la note.
struct DrawingSession: Identifiable {
    let id = UUID()
    /// L'identifiant de la pièce jointe d'un dessin repris, `nil` pour un nouveau dessin.
    let attachmentId: UUID?
    let data: Data?
}

/// L'état de la toile : le dessin, les outils, l'historique et ce qui a changé depuis le dernier enregistrement.
@MainActor
@Observable
final class DrawingCanvasModel: NSObject, PKCanvasViewDelegate {
    @ObservationIgnored let canvasView = PKCanvasView()
    @ObservationIgnored private let toolPicker = PKToolPicker()
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// Vrai quand le dessin a changé depuis le dernier enregistrement.
    @ObservationIgnored private(set) var hasUnsavedChanges = false
    @ObservationIgnored var onChange: (() -> Void)?
    /// La forme que le dernier trait redressé est devenu, pour les tests et pour VoiceOver.
    @ObservationIgnored private(set) var lastSnappedShape: ShapeRecognizer.Recognized.Kind?

    /// Observe si le doigt reste posé à la fin d'un trait.
    @ObservationIgnored let holdTracker = StrokeHoldTracker()
    @ObservationIgnored private var strokeCount = 0

    /// La marge de toile gardée libre autour du tracé, pour qu'on puisse toujours continuer à dessiner.
    private static let spareCanvas: CGFloat = 600

    init(data: Data?) {
        super.init()
        if let data, let drawing = DrawingRenderer.drawing(from: data) { canvasView.drawing = drawing }
        canvasView.delegate = self
        // Papier blanc en tout temps : le dessin est le même sur la carte, à l'écran et à l'export (décision D86).
        canvasView.overrideUserInterfaceStyle = .light
        canvasView.backgroundColor = .white
        canvasView.isOpaque = true
        canvasView.alwaysBounceVertical = true
        canvasView.alwaysBounceHorizontal = true
        canvasView.minimumZoomScale = 1
        canvasView.maximumZoomScale = 4
        canvasView.tool = PKInkingTool(.pen, color: .black, width: 4)
        canvasView.accessibilityIdentifier = "drawing.canvas"
        canvasView.addGestureRecognizer(holdTracker)
        strokeCount = canvasView.drawing.strokes.count
        toolPicker.addObserver(canvasView)
        refreshHistory()
    }

    /// Qui peut dessiner : le doigt et le stylet, ou le stylet seul (le doigt fait alors défiler la toile).
    func setAllowsFinger(_ allows: Bool) {
        canvasView.drawingPolicy = allows ? .anyInput : .pencilOnly
    }

    /// Montre la palette d'outils d'Apple : stylo, feutre, crayon, gomme, lasso, règle et couleurs.
    func showTools() {
        toolPicker.setVisible(true, forFirstResponder: canvasView)
        canvasView.becomeFirstResponder()
    }

    func hideTools() {
        toolPicker.setVisible(false, forFirstResponder: canvasView)
        canvasView.resignFirstResponder()
    }

    /// Agrandit la toile à la taille de l'écran et à celle du dessin, avec de la place libre autour.
    func fit(to size: CGSize) {
        guard size.width > 0, size.height > 0 else { return }
        let drawn = canvasView.drawing.bounds
        let width = max(size.width, drawn.isNull ? 0 : drawn.maxX + Self.spareCanvas)
        let height = max(size.height * 2, drawn.isNull ? 0 : drawn.maxY + Self.spareCanvas)
        let target = CGSize(width: width, height: height)
        if canvasView.contentSize != target { canvasView.contentSize = target }
    }

    /// Amène la vue sur le début du tracé d'un dessin repris.
    func scrollToDrawing() {
        let drawn = canvasView.drawing.bounds
        guard !drawn.isNull, !drawn.isEmpty else { return }
        canvasView.setContentOffset(CGPoint(x: max(0, drawn.minX - 40), y: max(0, drawn.minY - 40)), animated: false)
    }

    var isEmpty: Bool { canvasView.drawing.strokes.isEmpty }

    var data: Data { canvasView.drawing.dataRepresentation() }

    func markSaved() { hasUnsavedChanges = false }

    func markUnsaved() { hasUnsavedChanges = true }

    func undo() {
        canvasView.undoManager?.undo()
        refreshHistory()
    }

    func redo() {
        canvasView.undoManager?.redo()
        refreshHistory()
    }

    private func refreshHistory() {
        let manager = canvasView.undoManager
        if canUndo != (manager?.canUndo ?? false) { canUndo = manager?.canUndo ?? false }
        if canRedo != (manager?.canRedo ?? false) { canRedo = manager?.canRedo ?? false }
    }

    // MARK: - Redresser une forme (décision D88)

    /// La fin du trait et son enregistrement dans le dessin n'arrivent pas dans un ordre garanti : on laisse passer un instant.
    private func scheduleSnapCheck() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            self?.snapLastStrokeIfHeld()
        }
    }

    /// Si le dernier trait s'est terminé doigt immobile et ressemble à une forme, il est remplacé par la forme propre.
    /// « Annuler » rend le trait tel qu'il a été tracé.
    func snapLastStrokeIfHeld(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        guard holdTracker.lastEndedHeld, now - holdTracker.lastEndTime < 1,
            canvasView.tool is PKInkingTool,
            canvasView.drawing.strokes.count == strokeCount,
            var stroke = canvasView.drawing.strokes.last
        else { return }
        holdTracker.consume()

        let drawn = stroke.path.interpolatedPoints(by: .distance(3)).map { $0.location.applying(stroke.transform) }
        guard let recognized = ShapeRecognizer.recognize(drawn) else { return }

        let points = Array(stroke.path)
        let sizes = points.map(\.size)
        let size = sizes.isEmpty ? CGSize(width: 4, height: 4) : CGSize(
            width: sizes.map(\.width).reduce(0, +) / CGFloat(sizes.count),
            height: sizes.map(\.height).reduce(0, +) / CGFloat(sizes.count)
        )
        let outline = ShapeRecognizer.resampled(recognized.outline, spacing: 3)
        let controlPoints = outline.enumerated().map { index, location in
            PKStrokePoint(
                location: location,
                timeOffset: Double(index) * 0.004,
                size: size,
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        stroke = PKStroke(ink: stroke.ink, path: PKStrokePath(controlPoints: controlPoints, creationDate: .now))

        var updated = canvasView.drawing
        updated.strokes[updated.strokes.count - 1] = stroke
        replaceDrawing(with: updated)
        lastSnappedShape = recognized.kind
        canvasView.accessibilityValue = recognized.kind.accessibilityName
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Remplace le dessin en gardant l'historique : « Annuler » rend l'ancien dessin, « Rétablir » le nouveau.
    private func replaceDrawing(with drawing: PKDrawing) {
        let previous = canvasView.drawing
        canvasView.undoManager?.registerUndo(withTarget: self) { model in
            MainActor.assumeIsolated { model.replaceDrawing(with: previous) }
        }
        canvasView.drawing = drawing
        // Poser un dessin à la main ne prévient pas le délégué : on le fait pour l'enregistrement et l'historique.
        canvasViewDrawingDidChange(canvasView)
    }

    // MARK: - PKCanvasViewDelegate

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        // Un trait de plus : s'il s'est terminé doigt posé, on le redresse. Remplacer un trait ne change pas leur nombre.
        let count = canvasView.drawing.strokes.count
        let strokeWasAdded = count == strokeCount + 1
        strokeCount = count
        if strokeWasAdded { scheduleSnapCheck() }
        hasUnsavedChanges = true
        fit(to: canvasView.bounds.size)
        refreshHistory()
        onChange?()
    }
}

/// La toile PencilKit, dans SwiftUI.
private struct DrawingCanvasView: UIViewRepresentable {
    let model: DrawingCanvasModel

    func makeUIView(context: Context) -> PKCanvasView {
        model.canvasView
    }

    func updateUIView(_ canvasView: PKCanvasView, context: Context) {
        model.fit(to: canvasView.bounds.size)
    }
}

/// Dessiner ou écrire à la main dans une note (décision D86). La palette d'outils est celle d'Apple, la même que dans Notes.
/// Le dessin est enregistré tout seul, 1,5 seconde après le dernier trait, à la fermeture et quand l'app passe en arrière-plan.
struct DrawingEditorView: View {
    /// Enregistre le dessin. Reçoit l'identifiant de la pièce jointe (`nil` pour un nouveau dessin) et renvoie celui sous lequel
    /// il est gardé, `nil` si l'enregistrement a échoué.
    let save: (UUID?, Data) async -> UUID?
    /// Appelé à la fermeture avec l'identifiant du dessin gardé, `nil` si rien n'a été gardé.
    let onClose: (UUID?) -> Void

    @State private var model: DrawingCanvasModel
    @State private var attachmentId: UUID?
    /// L'attente avant le prochain enregistrement automatique.
    @State private var debounceTask: Task<Void, Never>?
    /// Le dernier enregistrement demandé : le suivant l'attend.
    @State private var saveChain: Task<Void, Never>?
    @State private var saveFailed = false
    @AppStorage("drawingAllowsFinger") private var allowsFinger = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    init(
        session: DrawingSession,
        save: @escaping (UUID?, Data) async -> UUID?,
        onClose: @escaping (UUID?) -> Void
    ) {
        _model = State(initialValue: DrawingCanvasModel(data: session.data))
        _attachmentId = State(initialValue: session.attachmentId)
        self.save = save
        self.onClose = onClose
    }

    var body: some View {
        NavigationStack {
            DrawingCanvasView(model: model)
                .ignoresSafeArea(.container, edges: .bottom)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        HStack {
                            Button {
                                model.undo()
                            } label: {
                                Image(systemName: "arrow.uturn.backward")
                            }
                            .disabled(!model.canUndo)
                            .accessibilityLabel(Text("Annuler", bundle: .module))
                            .accessibilityIdentifier("drawing.undo")
                            Button {
                                model.redo()
                            } label: {
                                Image(systemName: "arrow.uturn.forward")
                            }
                            .disabled(!model.canRedo)
                            .accessibilityLabel(Text("Rétablir", bundle: .module))
                            .accessibilityIdentifier("drawing.redo")
                        }
                    }
                    ToolbarItem(placement: .principal) {
                        Menu {
                            Picker(selection: $allowsFinger) {
                                Label {
                                    Text("Dessiner avec le doigt", bundle: .module)
                                } icon: {
                                    Image(systemName: "hand.draw")
                                }
                                .tag(true)
                                Label {
                                    Text("Apple Pencil seulement", bundle: .module)
                                } icon: {
                                    Image(systemName: "pencil.tip")
                                }
                                .tag(false)
                            } label: {
                                Text("Dessiner avec", bundle: .module)
                            }
                        } label: {
                            Image(systemName: allowsFinger ? "hand.draw" : "pencil.tip")
                        }
                        .accessibilityLabel(Text("Dessiner avec le doigt ou le stylet", bundle: .module))
                        .accessibilityIdentifier("drawing.input")
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            close()
                        } label: {
                            Text("Terminé", bundle: .module).bold()
                        }
                        .accessibilityIdentifier("drawing.done")
                    }
                }
        }
        .interactiveDismissDisabled()
        .task {
            model.setAllowsFinger(allowsFinger)
            model.onChange = { scheduleSave() }
            // La palette a besoin que la toile soit déjà à l'écran pour la recevoir.
            try? await Task.sleep(for: .milliseconds(150))
            model.scrollToDrawing()
            model.showTools()
        }
        .onChange(of: allowsFinger) { _, value in model.setAllowsFinger(value) }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            Task { await saveNow() }
        }
        .alert(Text("Le dessin n'a pas pu être gardé", bundle: .module), isPresented: $saveFailed) {
            Button {} label: { Text("OK", bundle: .module) }
        } message: {
            Text("Essaie encore dans un instant.", bundle: .module)
        }
    }

    /// Enregistre 1,5 seconde après le dernier trait.
    private func scheduleSave() {
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(for: .milliseconds(1_500))
            guard !Task.isCancelled else { return }
            await saveNow()
        }
    }

    /// Enregistre le dessin s'il a changé. Un nouveau dessin sans trait n'est pas gardé : il n'entre pas dans la note.
    private func saveNow() async {
        // Les enregistrements se suivent : deux à la fois créeraient deux fois le même nouveau dessin.
        let previous = saveChain
        let task = Task { @MainActor in
            await previous?.value
            await performSave()
        }
        saveChain = task
        await task.value
    }

    private func performSave() async {
        guard model.hasUnsavedChanges, attachmentId != nil || !model.isEmpty else { return }
        let data = model.data
        model.markSaved()
        if let id = await save(attachmentId, data) {
            attachmentId = id
        } else {
            model.markUnsaved()
            saveFailed = true
        }
    }

    private func close() {
        model.hideTools()
        Task {
            debounceTask?.cancel()
            await saveNow()
            onClose(attachmentId)
            dismiss()
        }
    }
}
