import MinglezyCore
import Observation
import SwiftUI

/// Un favori de l'accueil : une note ou une tâche.
enum FavoriteItem: Identifiable {
    case note(Note)
    case task(TaskItem)

    var id: UUID {
        switch self {
        case .note(let note): note.id
        case .task(let task): task.id
        }
    }

    var updatedAt: Date {
        switch self {
        case .note(let note): note.updatedAt
        case .task(let task): task.updatedAt
        }
    }
}

@MainActor
@Observable
final class HomeModel {
    private(set) var recents: [Note] = []
    private(set) var dueTasks: [TaskItem] = []
    private(set) var favoriteNotes: [Note] = []
    private(set) var favoriteTasks: [TaskItem] = []
    private(set) var hasLoaded = false

    /// Les favoris, notes et tâches mêlées, du plus récemment modifié au plus ancien.
    var favorites: [FavoriteItem] {
        (favoriteNotes.map(FavoriteItem.note) + favoriteTasks.map(FavoriteItem.task))
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    /// Suit la base : la liste se met à jour toute seule à chaque modification.
    func observe(_ repository: NoteRepository) async {
        do {
            for try await notes in repository.observeRecent() {
                recents = notes
                hasLoaded = true
            }
        } catch {
            hasLoaded = true
        }
    }

    /// Les tâches en retard et celles du jour.
    func observeTasks(_ repository: TaskRepository) async {
        do {
            for try await lists in repository.observeLists(doneLimit: 0) {
                dueTasks = TaskGrouping.dueTodayOrOverdue(lists.open)
            }
        } catch {
            dueTasks = []
        }
    }

    func observeFavoriteNotes(_ repository: NoteRepository) async {
        do {
            for try await notes in repository.observeFavorites() {
                favoriteNotes = notes
            }
        } catch {
            favoriteNotes = []
        }
    }

    func observeFavoriteTasks(_ repository: TaskRepository) async {
        do {
            for try await tasks in repository.observeFavorites() {
                favoriteTasks = tasks
            }
        } catch {
            favoriteTasks = []
        }
    }
}

/// Accueil : tâches du jour et en retard, favoris, puis notes récentes.
public struct HomeView: View {
    private let services: AppServices
    @State private var model = HomeModel()
    @State private var origins = OriginTitleModel()
    @State private var editingTask: TaskItem?
    @State private var moving: MoveTarget?
    @State private var showsSettings = false

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        let favorites = model.favorites
        Group {
            if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else if model.recents.isEmpty && model.dueTasks.isEmpty && favorites.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Tout commence ici", bundle: .module)
                    } icon: {
                        Image(systemName: "house")
                    }
                } description: {
                    Text("Appuie sur le bouton plus pour écrire ta première note.", bundle: .module)
                }
            } else {
                List {
                    if !model.dueTasks.isEmpty {
                        Section {
                            ForEach(model.dueTasks) { task in taskRow(task) }
                        } header: {
                            Text("Aujourd'hui", bundle: .module)
                        }
                    }
                    if !favorites.isEmpty {
                        Section {
                            ForEach(favorites) { favorite in
                                switch favorite {
                                case .note(let note): noteRow(note)
                                case .task(let task): taskRow(task)
                                }
                            }
                        } header: {
                            Text("Favoris", bundle: .module)
                        }
                    }
                    if !model.recents.isEmpty {
                        Section {
                            ForEach(model.recents) { note in noteRow(note) }
                        } header: {
                            Text("Récentes", bundle: .module)
                        }
                    }
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .navigationTitle(Text("Accueil", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsSettings = true
                } label: {
                    Label {
                        Text("Réglages", bundle: .module)
                    } icon: {
                        Image(systemName: "gearshape")
                    }
                }
                .accessibilityIdentifier("home.settings")
            }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView(services: services)
        }
        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task { await model.observe(services.notes) }
        .task { await model.observeTasks(services.tasks) }
        .task { await model.observeFavoriteNotes(services.notes) }
        .task { await model.observeFavoriteTasks(services.tasks) }
        .task { await origins.observe(services.notes) }
        .moveSheet($moving, services: services)
        .sheet(item: $editingTask) { task in
            TaskEditorScreen(task: task, services: services, isNew: false)
        }
    }

    private func noteRow(_ note: Note) -> some View {
        NavigationLink(value: note) {
            NoteRow(note: note)
        }
        .noteActions(note, services: services, moving: $moving)
    }

    private func taskRow(_ task: TaskItem) -> some View {
        TaskRow(
            task: task,
            originTitle: origins.title(for: task),
            onToggle: { Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) } },
            onOpen: { editingTask = task }
        )
        .taskActions(task, services: services, moving: $moving)
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { HomeView(services: services) }
    }
}
