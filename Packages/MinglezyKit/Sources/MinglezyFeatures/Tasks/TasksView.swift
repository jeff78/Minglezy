import MinglezyCore
import Observation
import SwiftUI

/// Suit les tâches dans la base : les listes se mettent à jour à chaque modification.
@MainActor
@Observable
final class TaskListModel {
    private(set) var lists = TaskLists()
    private(set) var tree = SpaceTree()
    private(set) var hasLoaded = false

    func observe(_ repository: TaskRepository) async {
        do {
            for try await lists in repository.observeLists() {
                self.lists = lists
                hasLoaded = true
            }
        } catch {
            hasLoaded = true
        }
    }

    /// Les espaces servent aux puces de filtre : sans eux, la liste reste complète.
    func observeSpaces(_ repository: SpaceRepository) async {
        do {
            for try await overview in repository.observeOverview() {
                tree = overview.tree
            }
        } catch {}
    }
}

/// Les tâches, en liste regroupée par échéance ou en calendrier, filtrées par espace au besoin.
public struct TasksView: View {
    private let services: AppServices
    @State private var model = TaskListModel()
    @State private var origins = OriginTitleModel()
    @State private var editing: Editing?
    @State private var moving: MoveTarget?
    /// Liste ou calendrier, retenu d'un lancement à l'autre.
    @AppStorage(TasksViewMode.key) private var showsCalendar = false
    /// Le filtre ne se retient pas : un filtre oublié cacherait des tâches au prochain lancement.
    @State private var folderFilter: TaskFolderFilter = .all
    @Environment(TasksContext.self) private var context: TasksContext?

    /// La tâche ouverte dans la feuille, existante ou toute neuve.
    private struct Editing: Identifiable {
        let task: TaskItem
        let isNew: Bool
        var id: UUID { task.id }
    }

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        let tree = model.tree
        // Un espace qui n'existe plus (corbeille) ne doit plus rien cacher.
        let filter = folderFilter.resolved(in: tree)
        let chips = TaskFolderChips(openTasks: model.lists.open, in: tree, keeping: filter)
        let open = model.lists.open.filter { filter.includes($0, in: tree) }
        let done = model.lists.done.filter { filter.includes($0, in: tree) }
        let sections = TaskGrouping.sections(for: open)
        Group {
            if showsCalendar {
                TaskCalendarView(services: services, filter: filter, tree: tree)
            } else if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else if sections.isEmpty && done.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Aucune tâche", bundle: .module)
                    } icon: {
                        Image(systemName: "checklist")
                    }
                } description: {
                    emptyDescription(for: filter)
                } actions: {
                    Button {
                        editing = Editing(task: TaskItem(spaceId: filter.spaceId), isNew: true)
                    } label: {
                        Text("Ajouter une tâche", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("tasks.add")
                }
            } else {
                List {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.tasks) { task in
                                row(for: task)
                            }
                        } header: {
                            header(for: section.kind)
                        }
                    }
                    if !done.isEmpty {
                        Section {
                            ForEach(done) { task in
                                row(for: task)
                            }
                        } header: {
                            Text("Terminées", bundle: .module)
                        }
                    }
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if chips.isVisible {
                TaskFolderFilterBar(chips: chips, selection: $folderFilter)
            }
        }
        // Le bouton plus range la tâche neuve dans l'espace choisi, sinon elle disparaîtrait de la liste filtrée.
        .onChange(of: filter, initial: true) { _, chosen in
            context?.folderId = chosen.spaceId
        }
        .navigationTitle(Text("Tâches", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsCalendar.toggle()
                } label: {
                    Image(systemName: showsCalendar ? "list.bullet" : "calendar")
                }
                .accessibilityLabel(
                    showsCalendar ? Text("Afficher la liste", bundle: .module) : Text("Afficher le calendrier", bundle: .module)
                )
                .accessibilityIdentifier("tasks.viewMode")
            }
        }
        .task { await model.observe(services.tasks) }
        .task { await model.observeSpaces(services.spaces) }
        .task { await origins.observe(services.notes) }
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { target in
            TaskEditorScreen(task: target.task, services: services, isNew: target.isNew)
        }
    }

    private func row(for task: TaskItem) -> some View {
        TaskRow(
            task: task,
            originTitle: origins.title(for: task),
            onToggle: { toggle(task) },
            onOpen: { editing = Editing(task: task, isNew: false) }
        )
        .taskActions(task, services: services, moving: $moving)
    }

    /// Ce que dit l'écran vide : le message d'origine, ou celui de l'espace choisi dans les puces.
    @ViewBuilder
    private func emptyDescription(for filter: TaskFolderFilter) -> some View {
        switch filter {
        case .all: Text("Les tâches que tu crées apparaîtront ici avec leur échéance.", bundle: .module)
        case .unfiled: Text("Les tâches sans dossier apparaîtront ici.", bundle: .module)
        case .space: Text("Les tâches rangées dans ce dossier apparaîtront ici.", bundle: .module)
        }
    }

    @ViewBuilder
    private func header(for kind: TaskSection.Kind) -> some View {
        switch kind {
        case .overdue: Text("En retard", bundle: .module).foregroundStyle(.red)
        case .today: Text("Aujourd'hui", bundle: .module)
        case .upcoming: Text("À venir", bundle: .module)
        case .noDate: Text("Sans date", bundle: .module)
        }
    }

    private func toggle(_ task: TaskItem) {
        Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { TasksView(services: services) }
    }
}
