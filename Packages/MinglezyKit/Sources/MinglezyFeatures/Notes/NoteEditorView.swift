import MinglezyCore
import MinglezyEditor
import MinglezyUI
import PhotosUI
import QuickLook
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Écran d'édition d'une note : un titre, puis le contenu riche.
public struct NoteEditorView: View {
    @State var model: NoteEditorModel
    @State var showPhotoPicker = false
    @State var showCamera = false
    @State var photoItems: [PhotosPickerItem] = []
    @State var showsFileImporter = false
    @State var importerTypes: [UTType] = [.item]
    @State var showsRecorder = false
    @State var showsPlacePicker = false
    @State var showsLinkPrompt = false
    @State var linkText = ""
    @State var showsInvalidLink = false
    @State var isAddingLink = false
    @State var previewURL: URL?
    @State var showsAttachmentError = false
    @State var convertedTask: TaskItem?
    /// Vrai quand la tâche en cours de création vient d'une ligne : une fois enregistrée, la ligne y est liée.
    @State var convertsALine = false
    @State private var openedTask: TaskItem?
    @State var showsNoteTasks = false
    @State var showSpacePicker = false
    @State var space: Space?
    @State var showsPaywall = false
    @State var extractionNote: Note?
    @State var showsScanner = false
    @State var drawingSession: DrawingSession?
    @State var pdfSession: PDFAnnotationSession?
    /// Le dernier PDF ouvert, gardé après la fermeture pour effacer sa copie de travail et refaire sa carte.
    @State var lastPDFSession: PDFAnnotationSession?
    /// Vrai quand le PDF ouvert a reçu des annotations : à la fermeture, sa carte est refaite.
    @State var pdfWasAnnotated = false
    @State private var duplicates = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SuggestionCenter.self) private var suggestionCenter: SuggestionCenter?

    let services: AppServices
    private let autofocus: Bool
    private let startWithPhoto: Bool

    /// - Parameters:
    ///   - isNew: la note n'existe pas encore en base, elle y entre dès qu'on y écrit quelque chose.
    ///   - autofocus: ouvre le clavier dans le contenu dès l'affichage.
    ///   - startWithPhoto: ouvre tout de suite le choix d'une photo.
    public init(
        note: Note,
        services: AppServices,
        isNew: Bool = false,
        autofocus: Bool = false,
        startWithPhoto: Bool = false
    ) {
        _model = State(initialValue: NoteEditorModel(note: note, notes: services.notes, isNew: isNew))
        self.services = services
        self.autofocus = autofocus
        self.startWithPhoto = startWithPhoto
    }

    public var body: some View {
        VStack(spacing: 0) {
            TextField(
                "",
                text: Binding(get: { model.title }, set: { model.title = $0 }),
                prompt: Text("Titre", bundle: .module)
            )
            .font(.title2.bold())
            .submitLabel(.next)
            .onSubmit { model.controller.focus() }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityIdentifier("note.title")

            spaceButton

            ZStack(alignment: .topLeading) {
                BlockEditor(
                    blocks: model.blocks,
                    controller: model.controller,
                    autofocus: autofocus,
                    media: AttachmentCards.media(store: services.attachments)
                ) { id in
                    services.attachments.data(for: id).flatMap(UIImage.init(data:))
                }
                if model.controller.isEmpty {
                    Text("Commence à écrire", bundle: .module)
                        .foregroundStyle(.readableSecondary)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: duplicates)
        .toolbarVisibility(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                attachmentMenu
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        model.setFavorite(!model.isFavorite)
                    } label: {
                        Label {
                            model.isFavorite ? Text("Désépingler", bundle: .module) : Text("Épingler", bundle: .module)
                        } icon: {
                            Image(systemName: model.isFavorite ? "pin.slash" : "pin")
                        }
                    }
                    .accessibilityIdentifier("note.menu.pin")
                    Button {
                        Task {
                            if await model.duplicate() != nil { duplicates += 1 }
                        }
                    } label: {
                        Label {
                            Text("Dupliquer", bundle: .module)
                        } icon: {
                            Image(systemName: "plus.square.on.square")
                        }
                    }
                    .accessibilityIdentifier("note.menu.duplicate")
                    Button {
                        showSpacePicker = true
                    } label: {
                        Label {
                            Text("Ranger dans", bundle: .module)
                        } icon: {
                            Image(systemName: "folder")
                        }
                    }
                    Button {
                        Task {
                            guard let snapshot = await model.persistedSnapshot() else { return }
                            convertsALine = false
                            convertedTask = TaskItem(convertingFrom: snapshot)
                        }
                    } label: {
                        Label {
                            Text("Transformer en tâche", bundle: .module)
                        } icon: {
                            Image(systemName: "checklist")
                        }
                    }
                    // Une case déjà liée à une tâche vivante n'en refait pas une : on propose plutôt d'ouvrir cette tâche.
                    if let linkedTask {
                        Button {
                            openedTask = linkedTask
                        } label: {
                            Label {
                                Text("Voir la tâche liée", bundle: .module)
                            } icon: {
                                Image(systemName: "link")
                            }
                        }
                        .accessibilityIdentifier("note.menu.linkedTask")
                    } else if model.controller.caretOnOpenCheckbox {
                        Button {
                            convertLine()
                        } label: {
                            Label {
                                Text("Transformer la ligne en tâche", bundle: .module)
                            } icon: {
                                Image(systemName: "checkmark.circle.badge.plus")
                            }
                        }
                    }
                    // Fonctions Minglezy Plus : un toucher sans abonnement ouvre l'écran d'abonnement.
                    Button {
                        extractTasks()
                    } label: {
                        Label {
                            Text("Extraire les tâches", bundle: .module)
                        } icon: {
                            Image(systemName: "wand.and.stars")
                        }
                    }
                    .accessibilityIdentifier("note.menu.extract")
                    Button(role: .destructive) {
                        Task {
                            await model.delete()
                            dismiss()
                        }
                    } label: {
                        Label {
                            Text("Supprimer la note", bundle: .module)
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel(Text("Plus d'actions", bundle: .module))
            }
        }
        .sheet(isPresented: $showSpacePicker) {
            SpacePickerSheet(services: services, currentSpaceId: model.spaceId) { model.setSpace($0) }
        }
        .task(id: model.spaceId) {
            space = await services.liveSpace(id: model.spaceId)
        }
        .photosPicker(
            isPresented: $showPhotoPicker,
            selection: $photoItems,
            maxSelectionCount: 20,
            matching: .any(of: [.images, .videos])
        )
        .fileImporter(isPresented: $showsFileImporter, allowedContentTypes: importerTypes, allowsMultipleSelection: true) { result in
            Task { await importFiles(result) }
        }
        .quickLookPreview($previewURL)
        .sheet(isPresented: $showsRecorder) {
            AudioRecorderSheet { url, name in
                Task { await insertFile(at: url, name: name, move: true) }
            }
        }
        .sheet(isPresented: $showsPlacePicker) {
            PlacePickerSheet { block in model.controller.insertAttachment(block) }
        }
        .alert(Text("Ajouter un lien", bundle: .module), isPresented: $showsLinkPrompt) {
            TextField(text: $linkText, prompt: Text("Adresse du site", bundle: .module)) { EmptyView() }
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button { addLink() } label: { Text("Ajouter", bundle: .module) }
            Button(role: .cancel) {} label: { Text("Annuler", bundle: .module) }
        } message: {
            Text("Colle ou tape l'adresse du site.", bundle: .module)
        }
        .alert(Text("Cette adresse n'est pas valide", bundle: .module), isPresented: $showsInvalidLink) {
            Button {} label: { Text("OK", bundle: .module) }
        } message: {
            Text("Vérifie l'adresse et essaie encore.", bundle: .module)
        }
        .alert(Text("Impossible d'ajouter ce fichier", bundle: .module), isPresented: $showsAttachmentError) {
            Button {} label: { Text("OK", bundle: .module) }
        } message: {
            Text("Le fichier n'a pas pu être lu.", bundle: .module)
        }
        .overlay {
            if isAddingLink {
                ProgressView()
                    .padding(20)
                    .background(.regularMaterial, in: .rect(cornerRadius: 14))
            }
        }
        .sheet(item: $convertedTask) { task in
            TaskEditorScreen(task: task, services: services, isNew: true) { saved in
                // La ligne devient la case de la tâche : cocher l'une termine l'autre (décision D58).
                if convertsALine { model.controller.linkCheckboxAtCaret(to: saved.id) }
            }
        }
        .sheet(item: $openedTask) { task in
            TaskEditorScreen(task: task, services: services, isNew: false)
        }
        .sheet(isPresented: $showsNoteTasks) {
            NoteTasksSheet(model: model, services: services)
        }
        .plusPaywall(isPresented: $showsPaywall, services: services)
        .sheet(item: $extractionNote) { note in
            TaskExtractionSheet(note: note, services: services)
        }
        .fullScreenCover(isPresented: $showsScanner) {
            DocumentScanner { pages in
                showsScanner = false
                Task { for page in pages { await insertPhoto(data: page) } }
            } onCancel: {
                showsScanner = false
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $pdfSession, onDismiss: pdfClosed) { session in
            PDFAnnotationView(
                session: session,
                store: services.attachments,
                onUpdate: pdfAnnotated,
                onDone: { pdfSession = nil }
            )
                .ignoresSafeArea()
        }
        .fullScreenCover(item: $drawingSession) { session in
            DrawingEditorView(session: session, save: saveDrawing) { id in
                if let id { drawingClosed(id: id) }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { capture in
                Task { await addCapture(capture) }
            }
            .ignoresSafeArea()
        }
        .task {
            guard startWithPhoto else { return }
            try? await Task.sleep(for: .milliseconds(400))
            // Sans appareil photo, comme sur le simulateur, on propose la photothèque.
            if CameraPicker.isAvailable { showCamera = true } else { showPhotoPicker = true }
        }
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await addPhotos(items) }
        }
        .onAppear {
            model.controller.onRequestImage = { showPhotoPicker = true }
            model.controller.onOpenAttachment = { openAttachment($0) }
            // Cocher une case liée termine la tâche, ou la rouvre.
            model.controller.onLinkedCheckboxToggled = { [tasks = services.tasks] taskId, done in
                Task { try? await tasks.setDone(done, id: taskId) }
            }
        }
        .task(id: model.noteId) { await model.observeTasks(services.tasks) }
        .onDisappear {
            model.captureContent()
            let center = suggestionCenter
            Task {
                await model.finish()
                // À la sortie, une seule suggestion discrète : ranger la note ou la transformer en tâches.
                if let center, let suggestion = await model.suggestion(using: services.suggestions) {
                    center.present(suggestion)
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            model.captureContent()
            Task { await model.flush() }
        }
    }
}

/// Écran de création : une note vide avec le clavier ouvert, présentée par-dessus l'app.
public struct NewNoteScreen: View {
    @Environment(\.dismiss) private var dismiss
    private let note: Note
    private let services: AppServices
    private let startWithPhoto: Bool

    public init(note: Note, services: AppServices, startWithPhoto: Bool = false) {
        self.note = note
        self.services = services
        self.startWithPhoto = startWithPhoto
    }

    public var body: some View {
        NavigationStack {
            NoteEditorView(
                note: note,
                services: services,
                isNew: true,
                autofocus: !startWithPhoto,
                startWithPhoto: startWithPhoto
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Terminé", bundle: .module)
                    }
                    .accessibilityIdentifier("note.done")
                }
            }
        }
    }
}
