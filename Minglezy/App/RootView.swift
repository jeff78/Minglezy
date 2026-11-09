import MinglezyCore
import MinglezyFeatures
import SwiftUI

/// Les quatre onglets de l'app (brief, section 10), avec le bouton de création toujours visible.
struct RootView: View {
    let services: AppServices
    @State private var creation: Creation?
    /// Une note ouverte par une adresse `minglezy://note/…` (décision D119).
    @State private var linkedNote: Note?
    @State private var suggestions = SuggestionCenter()
    @State private var tasksContext = TasksContext()
    @State private var showsOnboarding: Bool
    @Environment(\.scenePhase) private var scenePhase
    /// L'app s'ouvre sur les notes, même si les dossiers sont le premier onglet : écrire doit rester immédiat.
    @State private var selectedTab = AppTab.notes

    init(services: AppServices) {
        self.services = services
        // La bienvenue ne s'affiche qu'au tout premier lancement, sur une base vide.
        _showsOnboarding = State(initialValue: OnboardingState.shouldShow(services: services, arguments: TestLaunch.arguments))
    }

    var body: some View {
        ZStack {
            if showsOnboarding {
                OnboardingView(services: services) { finishOnboarding() }
            } else {
                tabs
            }
        }
        .task {
            // Ce qui est à la corbeille depuis plus de 30 jours disparaît pour de bon.
            _ = try? await services.trash.purgeExpired()
        }
        .task {
            // iOS ne garde que 64 notifications : au lancement, on remet les 64 rappels les plus proches (D128).
            await services.tasks.refreshReminders()
        }
        .task {
            // Une archive d'export déjà partagée est une copie complète des notes : elle ne reste pas sur l'iPhone.
            await services.export.removeLeftoverArchives()
        }
        .task {
            // Données d'exemple pour les captures de la fiche App Store (`-demo-data`), jamais chez un utilisateur.
            if TestLaunch.contains("-demo-data") {
                try? await DemoData.install(into: services)
            }
            // Deux notes reçues d'une autre personne, pour voir le partage sans deux comptes iCloud (D113), jamais chez un utilisateur.
            if TestLaunch.contains("-demo-shared") {
                try? await DemoData.installShared(into: services)
            }
            if TestLaunch.contains("-demo-shared-folder") {
                try? await DemoData.installSharedFolder(into: services)
            }
            // Beaucoup de dossiers, pour essayer les puces de filtre qui débordent (D67), jamais chez un utilisateur.
            if TestLaunch.contains("-many-folders") {
                try? await DemoData.installManyFolders(into: services)
            }
        }
        .task {
            // Une cinquantaine d'étiquettes, pour essayer la liste complète (D82), jamais chez un utilisateur.
            if TestLaunch.contains("-many-tags") {
                try? await DemoData.installManyTags(into: services)
            }
            // Une note avec chaque sorte de pièce jointe, pour la voir à l'écran (D84), jamais chez un utilisateur.
            if TestLaunch.contains("-demo-attachments") {
                try? await DemoData.installAttachments(into: services)
            }
        }
        .task(priority: .utility) {
            // Le texte des images, des scans et des PDF est lu sur l'appareil, en tâche de fond, pour la recherche (D93).
            await services.attachmentText.run()
        }
        .onChange(of: scenePhase) { _, phase in
            // Un fichier reçu d'iCloud peut arriver après sa fiche : on regarde de nouveau au retour dans l'app.
            guard phase == .active else { return }
            Task(priority: .utility) { await services.attachmentText.indexPending() }
        }
        .task {
            // La synchronisation tourne en arrière-plan : l'app n'attend jamais iCloud pour s'afficher.
            await services.sync.start()
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab("Dossiers", systemImage: "folder", value: AppTab.spaces) {
                NavigationStack {
                    SpacesView(services: services)
                        .createButton(for: .space, suggestions: suggestions, services: services) { creation = $0 }
                }
            }
            Tab("Notes", systemImage: "note.text", value: AppTab.notes) {
                NavigationStack {
                    NotesView(services: services).createButton(suggestions: suggestions, services: services) { creation = $0 }
                }
            }
            Tab("Tâches", systemImage: "checklist", value: AppTab.tasks) {
                NavigationStack {
                    TasksView(services: services)
                        .createButton(for: .task, suggestions: suggestions, services: services, tasksContext: tasksContext) {
                            creation = $0
                        }
                }
            }
            Tab("Recherche", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                NavigationStack { SearchView(services: services) }
            }
        }
        .fullScreenCover(item: $creation) { creation in
            switch creation {
            case .note(let note):
                NewNoteScreen(note: note, services: services)
            case .task(let task):
                TaskEditorScreen(task: task, services: services, isNew: true)
            case .space(let space):
                SpaceEditorScreen(space: space, services: services, isNew: true)
            }
        }
        .environment(suggestions)
        .environment(tasksContext)
        .sheet(item: $linkedNote) { note in
            NavigationStack {
                NoteEditorView(note: note, services: services)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Terminé") { linkedNote = nil }
                        }
                    }
            }
        }
        .onOpenURL { url in
            Task { await openDocument(url) }
        }
    }

    /// Une adresse `minglezy://note/<identifiant>` ouvre la note, si elle est sur cet iPhone et pas à la corbeille.
    private func openNote(for url: URL) async {
        guard !showsOnboarding, let id = NoteLink.noteId(in: url),
            let note = try? await services.notes.note(id: id), note.deletedAt == nil
        else { return }
        linkedNote = note
    }

    /// Un document envoyé par une autre app devient une note qui le contient (décision D84).
    private func openDocument(_ url: URL) async {
        if !url.isFileURL { return await openNote(for: url) }
        guard !showsOnboarding else { return }
        let isScoped = url.startAccessingSecurityScopedResource()
        defer { if isScoped { url.stopAccessingSecurityScopedResource() } }
        guard let note = try? await services.notes.createNote(importing: url) else { return }
        // La copie que le système a déposée chez nous ne sert plus à rien. Un fichier ailleurs n'est jamais effacé.
        if url.path(percentEncoded: false).contains("-Inbox/") || url.path(percentEncoded: false).hasPrefix(NSTemporaryDirectory()) {
            try? FileManager.default.removeItem(at: url)
        }
        selectedTab = .notes
        creation = .note(note)
    }

    /// Après la bienvenue, l'utilisateur arrive directement dans une note vide, clavier ouvert.
    private func finishOnboarding() {
        OnboardingState.markDone()
        showsOnboarding = false
        Task {
            // Le temps que les onglets soient en place avant de présenter la note.
            try? await Task.sleep(for: .milliseconds(350))
            creation = .note(Note())
        }
    }
}

/// Les onglets, du premier au dernier.
enum AppTab: Hashable {
    case spaces
    case notes
    case tasks
    case search
}

/// Ce que l'utilisateur veut créer avec le bouton plus.
enum Creation: Identifiable {
    case note(Note)
    case task(TaskItem)
    case space(Space)

    var id: UUID {
        switch self {
        case .note(let note): note.id
        case .task(let task): task.id
        case .space(let space): space.id
        }
    }
}

/// Ce que le bouton plus propose, selon l'onglet où l'on se trouve.
enum CreationTarget {
    /// Un appui crée une note, un appui long propose aussi une tâche.
    case note
    /// Un appui crée une tâche, un appui long propose aussi une note.
    case task
    /// Un appui crée un dossier.
    case space
}

extension View {
    /// Bouton rond flottant dans le coin bas droit, à portée du pouce.
    /// Le bandeau de suggestion se pose juste au-dessus du bouton plus, à portée du pouce.
    /// Avec `tasksContext`, la tâche créée est posée là où l'utilisateur regarde : au jour touché du calendrier,
    /// dans le dossier choisi par les puces.
    fileprivate func createButton(
        for target: CreationTarget = .note,
        suggestions: SuggestionCenter,
        services: AppServices,
        tasksContext: TasksContext? = nil,
        _ onCreate: @escaping (Creation) -> Void
    ) -> some View {
        overlay(alignment: .bottom) {
            VStack(alignment: .trailing, spacing: 12) {
                SuggestionBanner(center: suggestions, services: services)
                CreateButton(target: target, tasksContext: tasksContext, onCreate: onCreate)
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
            }
            // Pleine largeur, sinon la pile se réduit au bouton seul et se centre quand il n'y a pas de bandeau.
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
    }
}

private struct CreateButton: View {
    let target: CreationTarget
    let tasksContext: TasksContext?
    let onCreate: (Creation) -> Void

    /// Lue à l'appui, au moment où le jour et l'espace affichés comptent.
    private func newTask() -> TaskItem {
        tasksContext?.newTask() ?? TaskItem()
    }

    var body: some View {
        switch target {
        case .space:
            Button {
                onCreate(.space(Space(name: "")))
            } label: {
                plus
            }
        case .note, .task:
            Menu {
                Button {
                    onCreate(.note(Note()))
                } label: {
                    Label("Note", systemImage: "note.text")
                }
                Button {
                    onCreate(.task(newTask()))
                } label: {
                    Label("Tâche", systemImage: "checklist")
                }
            } label: {
                plus
            } primaryAction: {
                onCreate(target == .task ? .task(newTask()) : .note(Note()))
            }
        }
    }

    private var plus: some View {
        Label {
            switch target {
            case .note: Text("Nouvelle note")
            case .task: Text("Nouvelle tâche")
            case .space: Text("Nouveau dossier")
            }
        } icon: {
            Image(systemName: "plus")
        }
        .labelStyle(.iconOnly)
        .font(.title2.weight(.semibold))
        .frame(width: 44, height: 44)
    }
}

/// Affiché si la base locale ne peut pas être ouverte.
struct DatabaseErrorView: View {
    var body: some View {
        ContentUnavailableView(
            "Minglezy n'arrive pas à ouvrir tes données",
            systemImage: "exclamationmark.triangle",
            description: Text(
                "Tes notes sont toujours sur cet iPhone. Ferme l'app puis rouvre-la, et redémarre l'iPhone si le problème continue."
            )
        )
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        RootView(services: services)
    }
}
