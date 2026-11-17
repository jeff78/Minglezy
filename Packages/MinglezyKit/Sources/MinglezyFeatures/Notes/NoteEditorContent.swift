import MinglezyCore
import MinglezyEditor
import MinglezyUI
import PhotosUI
import QuickLook
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Le contenu d'une note ouverte : un titre, puis le contenu riche. `NoteEditorView` le montre une fois la note ouverte, ce qui
/// demande le mot de passe pour une note verrouillée.
struct NoteEditorContent: View {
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
    @State var openedTask: TaskItem?
    @State var showsNoteTasks = false
    @State var showSpacePicker = false
    @State var space: Space?
    @State var showsScanner = false
    @State var drawingSession: DrawingSession?
    @State var pdfSession: PDFAnnotationSession?
    /// Le dernier PDF ouvert, gardé après la fermeture pour effacer sa copie de travail et refaire sa carte.
    @State var lastPDFSession: PDFAnnotationSession?
    /// Vrai quand le PDF ouvert a reçu des annotations : à la fermeture, sa carte est refaite.
    @State var pdfWasAnnotated = false
    @State var duplicates = 0
    @State var lockPrompt: NoteLockPasswordSheet.Mode?
    /// L'écran d'abonnement des fonctions Plus de la note : verrouiller, commencer un partage (décision D127).
    @State var plusGate = PlusGate()
    /// La phrase qui dit, sans couper la frappe, qu'un calcul demande Minglezy Plus (D129). Montrée une fois par ouverture de la note.
    @State var showsCalculationHint = false
    @State var calculationHintWasShown = false
    @State var showsLockBlocked = false
    @State var offersBiometrics = false
    /// L'état de partage de la note, `nil` si elle n'est pas partagée (décision D113).
    @State var share: ShareInfo?
    @State var shareProblem: ShareProblem?
    @State var showsActivity = false
    /// L'historique des versions d'une note partagée (D129).
    @State var showsVersions = false
    @State var showsMentionPicker = false
    /// Les liens vers d'autres notes (décision D119) : le choix de la note, la note ouverte par un lien, et le lien cassé.
    /// Le son dont on affiche la transcription (décision D119).
    @State var transcriptSession: TranscriptSession?
    @State var graphSession: GraphSession?
    /// Le son qu'on renomme (identifiant) et le nom en cours de saisie.
    @State var renamedAudioId: UUID?
    @State var renameText = ""
    @State var showsRenamePrompt = false
    @State var showsNoteLinkPicker = false
    @State var openedLinkedNote: Note?
    @State var showsMissingLinkedNote = false
    /// L'aide sur les calculs, ouverte depuis le menu du trombone (décision D181).
    @State var showsCalculationHelp = false
    /// Une note en cours d'export (décision D119), le fichier prêt à partager, et l'échec éventuel.
    @State var isExporting = false
    @State var exportedFile: ExportedFile?
    @State var showsExportError = false
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SuggestionCenter.self) private var suggestionCenter: SuggestionCenter?

    let services: AppServices
    private let autofocus: Bool
    private let startWithPhoto: Bool

    /// Appelé quand la note vient d'être verrouillée de nouveau : l'écran revient à la demande du mot de passe.
    let onRelock: () -> Void

    init(
        note: Note,
        services: AppServices,
        isNew: Bool,
        autofocus: Bool,
        startWithPhoto: Bool,
        unlocked: UnlockedNote? = nil,
        onRelock: @escaping () -> Void = {}
    ) {
        let editorModel = NoteEditorModel(note: note, notes: services.notes, isNew: isNew, unlocked: unlocked)
        // Une note en lecture seule doit l'être dès le premier dessin de l'éditeur, pour que le clavier ne s'ouvre pas.
        let info = services.shares.infoNow(forNote: note.id)
        editorModel.controller.isReadOnly = info?.canEdit == false || editorModel.isUnreadable
        editorModel.controller.setHighlights(services.activity.highlightsNow(noteId: note.id))
        editorModel.controller.canMention = Self.canMention(info)
        _model = State(initialValue: editorModel)
        _share = State(initialValue: info)
        self.services = services
        self.autofocus = autofocus
        self.startWithPhoto = startWithPhoto
        self.onRelock = onRelock
    }

    var body: some View {
        VStack(spacing: 0) {
            // Le titre est le plus grand texte de la note, au-dessus des titres du contenu, et passe à la ligne au lieu
            // d'être coupé (D134). Retour passe au contenu : un titre tient en un paragraphe.
            TextField(
                "",
                text: Binding(
                    get: { model.title },
                    set: { value in
                        if value.contains("\n") {
                            model.title = value.replacingOccurrences(of: "\n", with: "")
                            model.controller.focus()
                        } else {
                            model.title = value
                        }
                    }
                ),
                prompt: Text("Titre", bundle: .module),
                axis: .vertical
            )
            .font(.largeTitle.bold())
            .disabled(isReadOnly)
            .submitLabel(.next)
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityIdentifier("note.title")

            spaceButton
            readOnlyBanner
            calculationHint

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
        .toolbar { editorToolbar }
        .task { await observeSharing() }
        .task { await observeHighlights() }
        .sheet(isPresented: $showsActivity) { ShareActivityView(itemId: model.noteId, services: services) }
        .sheet(isPresented: $showsVersions) {
            NoteVersionsSheet(noteId: model.noteId, services: services, canRestore: !isReadOnly) { version in
                Task { await model.restore(version) }
            }
        }
        .modifier(
            NoteLinkPresentations(
                services: services,
                model: model,
                showsPicker: $showsNoteLinkPicker,
                opened: $openedLinkedNote,
                showsMissing: $showsMissingLinkedNote
            )
        )
        .task(id: model.noteId) { await refreshNoteLinks() }
        .onChange(of: model.isLocked) { updateTranscriptionMenu() }
        .onChange(of: isReadOnly) { updateRenameMenu() }
        .sheet(isPresented: $showsMentionPicker, onDismiss: { model.controller.focus() }) {
            MentionPicker(people: mentionCandidates) { person in
                model.controller.insertMention(id: person.id, name: person.name)
            }
        }
        .task(id: [isReadOnly, share != nil]) { await observeReceivedContent() }
        .alert(
            Text("Partage impossible", bundle: .module),
            isPresented: Binding(get: { shareProblem != nil }, set: { if !$0 { shareProblem = nil } }),
            presenting: shareProblem
        ) { _ in
            Button {
            } label: {
                Text("OK", bundle: .module)
            }
        } message: { problem in
            Text(problem.message)
        }
        .sheet(isPresented: $showSpacePicker) {
            SpacePickerSheet(services: services, currentSpaceId: model.spaceId) { model.setSpace($0) }
        }
        .plusGated(by: plusGate, services: services)
        .onChange(of: plusGate.isActive, initial: true) { _, _ in updateCalculationAccess() }
        .modifier(
            NoteLockPresentations(
                services: services,
                model: model,
                prompt: $lockPrompt,
                showsBlocked: $showsLockBlocked,
                offersBiometrics: $offersBiometrics
            )
        )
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
            AudioRecorderSheet { url, name, transcribes in
                Task {
                    let id = await insertFile(at: url, name: name, move: true)
                    if transcribes, let id, !model.isLocked {
                        // Le temps que la feuille d'enregistrement se referme.
                        try? await Task.sleep(for: .milliseconds(500))
                        transcriptSession = TranscriptSession(attachmentId: id, name: name, startsAutomatically: true)
                    }
                }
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
        .alert(Text("Renommer l'enregistrement", bundle: .module), isPresented: $showsRenamePrompt) {
            TextField(text: $renameText, prompt: Text("Nom", bundle: .module)) { EmptyView() }
                .accessibilityIdentifier("note.renameAudio.field")
            Button { renameAudio() } label: { Text("Renommer", bundle: .module) }
            Button(role: .cancel) {} label: { Text("Annuler", bundle: .module) }
        }
        .alert(Text("Cette adresse n'est pas valide", bundle: .module), isPresented: $showsInvalidLink) {
            Button {} label: { Text("OK", bundle: .module) }
        } message: {
            Text("Vérifie l'adresse et essaie encore.", bundle: .module)
        }
        .alert(Text("Calculer dans une note", bundle: .module), isPresented: $showsCalculationHelp) {
            Button {} label: { Text("OK", bundle: .module) }
        } message: {
            Text(
                """
                Écris 12 × 3 puis tape = à la fin de la ligne, et le résultat s'affiche. \
                Pour une équation, écris 2x + 3 = 11 puis tape ? à la fin de la ligne, \
                et la valeur de x s'affiche après une flèche.
                """,
                bundle: .module
            )
        }
        .alert(Text("Impossible d'ajouter ce fichier", bundle: .module), isPresented: $showsAttachmentError) {
            Button {} label: { Text("OK", bundle: .module) }
        } message: {
            Text("Le fichier n'a pas pu être lu.", bundle: .module)
        }
        .modifier(
            NoteOutputPresentations(
                model: model,
                services: services,
                isReadOnly: isReadOnly,
                transcript: $transcriptSession,
                graph: $graphSession,
                exported: $exportedFile,
                showsExportError: $showsExportError
            )
        )
        .overlay {
            if isAddingLink || isExporting {
                ProgressView()
                    .padding(20)
                    .background(.regularMaterial, in: .rect(cornerRadius: 14))
            }
        }
        .sheet(item: $openedTask) { task in
            TaskEditorScreen(task: task, services: services, isNew: false)
        }
        .sheet(isPresented: $showsNoteTasks) {
            NoteTasksSheet(model: model, services: services)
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
            services.openItems.open(model.noteId)
            model.controller.onRequestMention = { showsMentionPicker = true }
            model.controller.onRequestNoteLink = { showsNoteLinkPicker = true }
            updateTranscriptionMenu()
            updateRenameMenu()
            model.controller.onOpenNoteLink = { openLinkedNote(id: $0) }
            model.controller.onRequestImage = { showPhotoPicker = true }
            model.controller.onOpenAttachment = { openAttachment($0) }
            // Cocher une case liée termine la tâche, ou la rouvre.
            model.controller.onLinkedCheckboxToggled = { [tasks = services.tasks] taskId, done in
                Task { try? await tasks.setDone(done, id: taskId) }
            }
        }
        .task(id: model.noteId) { await model.observeTasks(services.tasks) }
        .onDisappear {
            // La note est vue : ce que les autres y ont écrit n'est plus surligné, et on peut de nouveau être prévenu.
            services.openItems.close(model.noteId)
            let seenId = model.noteId
            Task { try? await services.activity.markSeen(itemId: seenId) }
            model.captureContent()
            // Ces rappels retiennent la vue, donc le modèle et la clé d'une note verrouillée : ils sont défaits ici et remis à
            // chaque apparition, sinon le modèle d'une note fermée ne serait jamais libéré (D147).
            model.controller.onRequestMention = nil
            model.controller.onRequestNoteLink = nil
            model.controller.onOpenNoteLink = nil
            model.controller.onRequestImage = nil
            model.controller.onOpenAttachment = nil
            model.controller.onLinkedCheckboxToggled = nil
            // Quitter une note verrouillée la referme : la clé n'est gardée que pendant qu'on la lit.
            if model.isLocked { lockNotes() }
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
            // Passer en arrière-plan verrouille la note : au retour, le mot de passe est redemandé.
            if phase == .background, model.isLocked {
                relockNow()
            } else {
                Task { await model.flush() }
            }
        }
    }
}
