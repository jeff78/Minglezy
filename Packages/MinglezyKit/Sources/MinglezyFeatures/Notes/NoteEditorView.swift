import MinglezyCore
import MinglezyEditor
import MinglezyUI
import PhotosUI
import SwiftUI
import UIKit

/// Écran d'édition d'une note : un titre, puis le contenu riche.
public struct NoteEditorView: View {
    @State var model: NoteEditorModel
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State var photoItem: PhotosPickerItem?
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
    @State private var duplicates = 0
    @Environment(\.dismiss) private var dismiss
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
                BlockEditor(blocks: model.blocks, controller: model.controller, autofocus: autofocus) { id in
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
                    if CameraPicker.isAvailable {
                        Button {
                            showCamera = true
                        } label: {
                            Label {
                                Text("Prendre une photo", bundle: .module)
                            } icon: {
                                Image(systemName: "camera")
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
                    if DocumentScanner.isAvailable {
                        Button {
                            scanDocument()
                        } label: {
                            Label {
                                Text("Scanner un document", bundle: .module)
                            } icon: {
                                Image(systemName: "doc.viewfinder")
                            }
                        }
                    }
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
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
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
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { data in
                Task { await insertPhoto(data: data) }
            }
            .ignoresSafeArea()
        }
        .task {
            guard startWithPhoto else { return }
            try? await Task.sleep(for: .milliseconds(400))
            // Sans appareil photo, comme sur le simulateur, on propose la photothèque.
            if CameraPicker.isAvailable { showCamera = true } else { showPhotoPicker = true }
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await addPhoto(item) }
        }
        .onAppear {
            model.controller.onRequestImage = { showPhotoPicker = true }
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
