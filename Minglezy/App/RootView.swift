import MinglezyCore
import MinglezyFeatures
import SwiftUI

/// Les quatre onglets de l'app (brief, section 10). Chaque écran racine a son bouton de création dans la barre du haut (D131).
struct RootView: View {
    let services: AppServices
    /// La première note, une note ouverte par une adresse `minglezy://note/…` (D119) ou un document reçu : l'onglet Notes
    /// la pousse dans sa pile.
    @State private var noteOpener = NoteOpener()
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
        // `-force-dark` : le mode sombre pour la capture de la fiche App Store, car le simulateur ne suit pas son réglage d'apparence.
        // Sans argument (toujours le cas dans l'app publiée, D152), l'app suit l'iPhone.
        .preferredColorScheme(TestLaunch.contains("-force-dark") ? .dark : nil)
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
        // Données d'exemple et situations de test : uniquement dans les versions de développement, jamais dans l'app publiée (D152).
        #if DEBUG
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
            // De quoi remplir le schéma CloudKit de développement avant de le déployer en production (D170), jamais chez un utilisateur.
            if TestLaunch.contains("-demo-schema") {
                try? await DemoData.installSchema(into: services)
            }
        }
        #endif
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
                    SpacesView(services: services).suggestionBanner(suggestions, services: services)
                }
            }
            Tab("Notes", systemImage: "note.text", value: AppTab.notes) {
                NavigationStack {
                    NotesView(services: services).suggestionBanner(suggestions, services: services)
                }
            }
            Tab("Tâches", systemImage: "checklist", value: AppTab.tasks) {
                NavigationStack {
                    TasksView(services: services).suggestionBanner(suggestions, services: services)
                }
            }
            Tab("Recherche", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                NavigationStack { SearchView(services: services) }
            }
        }
        .environment(suggestions)
        .environment(tasksContext)
        .environment(noteOpener)
        .onOpenURL { url in
            Task { await openDocument(url) }
        }
    }

    /// Une adresse `minglezy://note/<identifiant>` ouvre la note, si elle est sur cet iPhone et pas à la corbeille.
    private func openNote(for url: URL) async {
        guard !showsOnboarding, let id = NoteLink.noteId(in: url),
            let note = try? await services.notes.note(id: id), note.deletedAt == nil
        else { return }
        selectedTab = .notes
        noteOpener.open(note, isNew: false)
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
        noteOpener.open(note, isNew: true)
    }

    /// Après la bienvenue, l'utilisateur arrive directement dans une note vide, clavier ouvert.
    private func finishOnboarding() {
        OnboardingState.markDone()
        showsOnboarding = false
        selectedTab = .notes
        noteOpener.open(Note(), isNew: true)
    }
}

/// Les onglets, du premier au dernier.
enum AppTab: Hashable {
    case spaces
    case notes
    case tasks
    case search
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
