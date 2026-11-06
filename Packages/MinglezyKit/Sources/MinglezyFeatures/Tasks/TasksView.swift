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
    @State private var showsSettings = false
    /// Vrai pendant « Réorganiser » : les tâches ouvertes ont une poignée pour les glisser dans leur groupe (D101).
    @State private var isReordering = false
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
                TaskCalendarView(services: services, filter: filter, tree: tree, filterRow: AnyView(filterRow(chips)))
            } else if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else {
                List {
                    filterRow(chips)
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.tasks) { task in
                                row(for: task)
                            }
                            .onMove { source, destination in move(section.tasks, from: source, to: destination) }
                        } header: {
                            header(for: section.kind)
                        }
                    }
                    // Toujours là, même sans tâche : le clavier reste ouvert d'une tâche ajoutée à la suivante.
                    Section {
                        QuickAddTaskRow(spaceId: filter.spaceId, identifier: "tasks.quickAdd", services: services)
                    } footer: {
                        if sections.isEmpty && done.isEmpty {
                            emptyDescription(for: filter)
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
                .environment(\.editMode, .constant(isReordering ? .active : .inactive))
            }
        }
        // Le calendrier n'a pas de poignées, et sans deux tâches dans un groupe il n'y a rien à ranger.
        .onChange(of: showsCalendar) { _, shown in
            if shown { isReordering = false }
        }
        // Le bouton plus range la tâche neuve dans l'espace choisi, sinon elle disparaîtrait de la liste filtrée.
        .onChange(of: filter, initial: true) { _, chosen in
            context?.folderId = chosen.spaceId
        }
        .navigationTitle(Text("Tâches", bundle: .module))
        .toolbar {
            if !showsCalendar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isReordering.toggle()
                    } label: {
                        Image(systemName: isReordering ? "checkmark" : "arrow.up.arrow.down")
                    }
                    .accessibilityLabel(
                        isReordering ? Text("Terminer la réorganisation", bundle: .module) : Text("Réorganiser", bundle: .module)
                    )
                    .accessibilityIdentifier("tasks.reorder")
                }
            }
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
            SettingsToolbarItem(isPresented: $showsSettings)
        }
        .settingsSheet(isPresented: $showsSettings, services: services)
        .task { await model.observe(services.tasks) }
        .task { await model.observeSpaces(services.spaces) }
        .task { await origins.observe(services.notes) }
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { target in
            TaskEditorScreen(task: target.task, services: services, isNew: target.isNew)
        }
    }

    /// Le filtre par dossier, première ligne de la liste, sous le titre. Il défile avec le reste : on ne le garde pas
    /// épinglé, il disparaît quand on descend (D72). Sans dossier à choisir, il n'y a pas de ligne.
    @ViewBuilder
    private func filterRow(_ chips: TaskFolderChips) -> some View {
        if chips.isVisible {
            Section {
                TaskFolderFilterBar(chips: chips, selection: $folderFilter)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets())
            }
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

    /// Glisse une tâche ouverte à sa nouvelle place, dans son groupe, et l'enregistre (D101).
    private func move(_ tasks: [TaskItem], from source: IndexSet, to destination: Int) {
        guard let first = source.first, tasks.indices.contains(first) else { return }
        var ordered = tasks
        ordered.move(fromOffsets: source, toOffset: destination)
        let moved = tasks[first].id
        Task { try? await services.tasks.reorder(orderedIds: ordered.map(\.id), moved: moved) }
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
