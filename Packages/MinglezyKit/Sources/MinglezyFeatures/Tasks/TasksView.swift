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
    /// Les listes intelligentes de tâches (D128) et celle qu'on ouvre.
    @State private var smartLists: [SmartTaskList] = []
    @State private var openedList: SmartTaskListRoute?
    @State private var showsNewSmartList = false
    @State private var plusGate = PlusGate()
    /// Le choix de plusieurs tâches à supprimer (D110).
    @State private var selecting = SelectionModel()
    /// Liste ou calendrier, retenu d'un lancement à l'autre.
    @AppStorage(TasksViewMode.key) private var showsCalendar = TasksViewMode.standardShowsCalendar
    /// Le filtre ne se retient pas : un filtre oublié cacherait des tâches au prochain lancement.
    @State private var folderFilter: TaskFolderFilter = .all
    /// La note neuve, poussée dans la pile quand l'appui long du bouton de création la choisit (D131).
    @State private var newNote: NoteOpening?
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
        // Une seule liste, comme dans un dossier : les tâches placées à la main d'abord, les autres dans l'ordre des échéances (D101).
        let ordered = TaskGrouping.folderOrder(for: open)
        Group {
            if showsCalendar {
                TaskCalendarView(services: services, filter: filter, tree: tree, selecting: selecting)
            } else if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else {
                List {
                    filterRow(chips)
                    // Un appui long sur une tâche ouverte la soulève, et on la dépose où l'on veut (D101).
                    Section {
                        // La ligne d'ajout fait partie du `ForEach` : lâchée dessus, une tâche passe en dernière (`TaskReordering.Entry`).
                        ForEach(TaskReordering.entries(of: ordered)) { entry in
                            switch entry.kind {
                            case .task(let task):
                                if selecting.isSelecting {
                                    row(for: task, selectable: true)
                                } else {
                                    row(for: task).draggableTask(task)
                                }
                            case .trailing:
                                EmptyView()
                            case .addRow:
                                // En fin de liste, comme « Nouveau rappel » dans Rappels (D135). Toujours là, même sans tâche : le
                                // clavier reste ouvert d'une tâche ajoutée à la suivante. Grisée pendant le choix, mais gardée :
                                // retirer la ligne alors qu'elle a le clavier fait planter la liste.
                                QuickAddTaskRow(spaceId: filter.spaceId, identifier: "tasks.quickAdd", services: services)
                                    .disabled(selecting.isSelecting)
                                    .opacity(selecting.isSelecting ? 0.4 : 1)
                            }
                        }
                        .onMove { source, destination in
                            TaskReordering.move(ordered, from: source, to: destination, services: services)
                        }
                        .dropDestination(for: TaskDragItem.self) { items, destination in
                            TaskReordering.drop(items, into: ordered, at: destination, services: services)
                        }
                    } footer: {
                        if ordered.isEmpty && done.isEmpty {
                            emptyDescription(for: filter)
                        }
                    }
                    if !done.isEmpty {
                        Section {
                            ForEach(done) { task in
                                row(for: task, selectable: selecting.isSelecting)
                            }
                        } header: {
                            Text("Terminées", bundle: .module)
                        }
                    }
                }
                // Le filtre se pose juste sous le titre, sans grand vide avant les tâches.
                .listSectionSpacing(.compact)
            }
        }
        // Le bouton plus range la tâche neuve dans l'espace choisi, sinon elle disparaîtrait de la liste filtrée.
        .onChange(of: filter, initial: true) { _, chosen in
            context?.folderId = chosen.spaceId
        }
        // Les tâches qu'on voit, pour « Tout sélectionner » et pour ne supprimer que celles-là (D110). Le calendrier tient la
        // même liste pour le jour touché.
        .onChange(of: ordered.map(\.id) + done.map(\.id), initial: true) { _, ids in
            if !showsCalendar { selecting.visibleIds = ids }
        }
        .onChange(of: showsCalendar) { _, _ in selecting.stop() }
        .toolbarVisibility(selecting.isSelecting ? .hidden : .automatic, for: .tabBar)
        .navigationTitle(Text("Tâches", bundle: .module))
        // Le calendrier garde son titre en haut et petit : la grille fixe a besoin de la place.
        .navigationBarTitleDisplayMode(showsCalendar ? .inline : .large)
        .toolbar {
            if selecting.isSelecting {
                SelectionToolbar(model: selecting, prefix: "tasks") { ids in try? await services.tasks.trash(ids: ids) }
            } else {
                // Dans le calendrier, le filtre par dossier est dans la barre : la grille et la liste du jour gardent la place (D103).
                if showsCalendar && chips.isVisible {
                    ToolbarItem(placement: .topBarLeading) {
                        TaskFolderFilterBar(chips: chips, selection: $folderFilter)
                    }
                }
                // Deux boutons, comme dans Rappels : le menu « … », puis l'ajout (D132).
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        TasksDisplayMenu(showsCalendar: $showsCalendar) { selecting.start() }
                        Divider()
                        smartListsMenu
                        SettingsMenuButton(isPresented: $showsSettings)
                    } label: {
                        Label {
                            Text("Options", bundle: .module)
                        } icon: {
                            Image(systemName: "ellipsis")
                        }
                    }
                    .accessibilityIdentifier("tasks.options")
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                NewTaskToolbarItem(
                    onNote: { newNote = NoteOpening(note: Note(), isNew: true) },
                    onTask: { editing = Editing(task: context?.newTask() ?? TaskItem(), isNew: true) }
                )
            }
        }
        .noteOpening($newNote, services: services)
        .settingsSheet(isPresented: $showsSettings, services: services)
        .task { await model.observe(services.tasks) }
        .task { await model.observeSpaces(services.spaces) }
        .task { await origins.observe(services.notes) }
        .task {
            do {
                for try await lists in services.smartTaskLists.observeAll() { smartLists = lists }
            } catch {}
        }
        .plusGated(by: plusGate, services: services)
        .navigationDestination(item: $openedList) { route in
            SmartTaskListView(services: services, listId: route.id)
        }
        .sheet(isPresented: $showsNewSmartList) {
            SmartTaskListSheet(services: services)
        }
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { target in
            TaskEditorScreen(task: target.task, services: services, isNew: target.isNew)
        }
    }

    /// Les listes intelligentes dans le menu : celles qui existent s'ouvrent sans abonnement, en créer une est une fonction Plus (D128).
    @ViewBuilder
    private var smartListsMenu: some View {
        ForEach(smartLists) { smartList in
            Button {
                openedList = SmartTaskListRoute(id: smartList.id)
            } label: {
                Label {
                    Text(verbatim: smartList.name)
                } icon: {
                    Image(systemName: "line.3.horizontal.decrease")
                }
            }
            .accessibilityIdentifier("tasks.smartList.\(smartList.name)")
        }
        Button {
            plusGate.perform(.smartTaskFilters, entitlements: services.entitlements) { showsNewSmartList = true }
        } label: {
            plusGate.menuLabel(
                Text("Nouvelle liste intelligente", bundle: .module), symbol: "line.3.horizontal.decrease", for: .smartTaskFilters)
        }
        .accessibilityIdentifier("tasks.newSmartList")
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

    @ViewBuilder
    private func row(for task: TaskItem, selectable: Bool = false) -> some View {
        let row = TaskRow(
            task: task,
            originTitle: origins.title(for: task),
            onToggle: { toggle(task) },
            onOpen: { editing = Editing(task: task, isNew: false) }
        )
        if selectable {
            row.selectable(task.id, in: selecting)
        } else {
            row.taskActions(task, services: services, moving: $moving)
        }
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

    private func toggle(_ task: TaskItem) {
        Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { TasksView(services: services) }
    }
}
