import MinglezyCore
import Observation
import SwiftUI

@MainActor
@Observable
final class HomeModel {
    private(set) var recents: [Note] = []
    private(set) var dueTasks: [TaskItem] = []
    private(set) var hasLoaded = false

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
}

/// Accueil : tâches du jour et en retard, puis notes récentes (les favoris viendront avec le jalon 3).
public struct HomeView: View {
    private let services: AppServices
    @State private var model = HomeModel()
    @State private var editingTask: TaskItem?

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        Group {
            if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else if model.recents.isEmpty && model.dueTasks.isEmpty {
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
                            ForEach(model.dueTasks) { task in
                                TaskRow(
                                    task: task,
                                    onToggle: { Task { try? await services.tasks.setDone(true, id: task.id) } },
                                    onOpen: { editingTask = task }
                                )
                            }
                        } header: {
                            Text("Aujourd'hui", bundle: .module)
                        }
                    }
                    if !model.recents.isEmpty {
                        Section {
                            ForEach(model.recents) { note in
                                NavigationLink(value: note) {
                                    NoteRow(note: note)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        Task { try? await services.notes.trash(id: note.id) }
                                    } label: {
                                        Label {
                                            Text("Supprimer", bundle: .module)
                                        } icon: {
                                            Image(systemName: "trash")
                                        }
                                    }
                                }
                            }
                        } header: {
                            Text("Récentes", bundle: .module)
                        }
                    }
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .navigationTitle(Text("Accueil", bundle: .module))
        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task { await model.observe(services.notes) }
        .task { await model.observeTasks(services.tasks) }
        .sheet(item: $editingTask) { task in
            TaskEditorScreen(task: task, services: services, isNew: false)
        }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { HomeView(services: services) }
    }
}
