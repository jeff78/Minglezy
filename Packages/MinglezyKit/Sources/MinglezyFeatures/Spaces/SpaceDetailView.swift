import MinglezyCore
import Observation
import MinglezyUI
import SwiftUI

@MainActor
@Observable
final class SpaceDetailModel {
    private(set) var contents: SpaceContents?

    func observe(_ repository: SpaceRepository, spaceId: UUID) async {
        do {
            for try await contents in repository.observeContents(of: spaceId) {
                self.contents = contents
            }
        } catch {
            contents = SpaceContents(space: nil)
        }
    }
}

/// Ce qu'on crée dans un dossier et qui s'ouvre en feuille. Une note, elle, est poussée dans la pile (D131).
private enum SpaceCreation: Identifiable {
    case task(TaskItem)
    case space(Space)

    var id: UUID {
        switch self {
        case .task(let task): task.id
        case .space(let space): space.id
        }
    }
}

/// Le contenu d'un dossier : les dossiers qu'il contient, les tâches ouvertes en haut, puis les notes.
struct SpaceDetailView: View {
    let spaceId: UUID
    let services: AppServices

    @State var model = SpaceDetailModel()
    @State private var creation: SpaceCreation?
    @State private var newNote: NoteOpening?
    @State private var editing: Space?
    @State private var editingTask: TaskItem?
    @State private var moving: MoveTarget?
    /// Le choix de plusieurs dossiers, tâches et notes à supprimer (D111).
    @State private var selecting = SelectionModel()
    /// Le partage dont fait partie le dossier, `nil` s'il n'est pas partagé (décision D113).
    @State var share: ShareInfo?
    /// L'écran d'abonnement de la fonction Plus du dossier : commencer un partage (décision D127).
    @State var plusGate = PlusGate()
    @State var shareProblem: ShareProblem?
    @State var showsActivity = false
    @Environment(\.dismiss) var dismiss

    var body: some View {
        Group {
            if let contents = model.contents {
                if let space = contents.space {
                    if contents.isEmpty {
                        ContentUnavailableView {
                            Label {
                                Text("Ce dossier est vide", bundle: .module)
                            } icon: {
                                Image(systemName: "folder")
                            }
                        } description: {
                            Text("Appuie sur le bouton plus en haut pour ajouter une note ou une tâche.", bundle: .module)
                        }
                        .scrollsWhenTooTall()
                    } else {
                        content(of: contents, space: space)
                    }
                } else {
                    ContentUnavailableView {
                        Label {
                            Text("Ce dossier n'existe plus.", bundle: .module)
                        } icon: {
                            Image(systemName: "folder")
                        }
                    }
                    .scrollsWhenTooTall()
                }
            } else {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            }
        }
        .navigationTitle(model.contents?.space?.name ?? "")
        .toolbarVisibility(selecting.isSelecting ? .hidden : .automatic, for: .tabBar)
        // Ce qu'on voit dans le dossier : « Tout sélectionner » le prend, et rien d'autre n'est supprimé (D111).
        .onChange(of: visibleIds, initial: true) { _, ids in selecting.visibleIds = ids }
        .toolbar {
            if selecting.isSelecting {
                SelectionToolbar(model: selecting, prefix: "space") { ids in await deleteChosen(ids) }
            } else {
                toolbar
            }
        }

        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task { await model.observe(services.spaces, spaceId: spaceId) }
        .task { await observeSharing() }
        .plusGated(by: plusGate, services: services)
        .sheet(isPresented: $showsActivity) { ShareActivityView(itemId: spaceId, services: services) }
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
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { space in
            SpaceEditorScreen(space: space, services: services, isNew: false)
        }
        .sheet(item: $editingTask) { task in
            TaskEditorScreen(task: task, services: services, isNew: false)
        }
        .noteOpening($newNote, services: services)
        .sheet(item: $creation) { creation in
            switch creation {
            case .task(let task): TaskEditorScreen(task: task, services: services, isNew: true)
            case .space(let space): SpaceEditorScreen(space: space, services: services, isNew: true)
            }
        }
    }

    /// Les sous-dossiers, les tâches ouvertes, les notes puis les tâches terminées, dans l'ordre de l'écran.
    private var visibleIds: [UUID] {
        guard let contents = model.contents else { return [] }
        return contents.children.map(\.id) + contents.tasks.map(\.id) + contents.notes.map(\.id) + contents.doneTasks.map(\.id)
    }

    /// Chaque élément choisi part à la corbeille par le dépôt qui lui correspond.
    private func deleteChosen(_ ids: [UUID]) async {
        guard let contents = model.contents else { return }
        let chosen = Set(ids)
        let spaces = contents.children.map(\.id).filter(chosen.contains)
        let tasks = (contents.tasks + contents.doneTasks).map(\.id).filter(chosen.contains)
        let notes = contents.notes.map(\.id).filter(chosen.contains)
        if !spaces.isEmpty { await services.discardSpaces(ids: spaces) }
        if !tasks.isEmpty { try? await services.tasks.trash(ids: tasks) }
        if !notes.isEmpty { await services.discardNotes(ids: notes) }
    }

    private func content(of contents: SpaceContents, space: Space) -> some View {
        List {
            if Collaboration.isEnabled, share != nil {
                Section { shareBanner }
            }
            childrenSection(of: contents)
            tasksSection(of: contents)
            notesSection(of: contents)
            if !contents.doneTasks.isEmpty {
                Section {
                    ForEach(contents.doneTasks) { task in
                        if selecting.isSelecting {
                            taskRow(task).selectable(task.id, in: selecting)
                        } else {
                            taskRow(task)
                        }
                    }
                } header: {
                    Text("Terminées", bundle: .module)
                }
            }
        }
    }

    /// La partie « Tâches » n'existe qu'à partir de la première tâche : un dossier neuf n'affiche pas de section vide.
    /// Jusque-là, on ajoute une tâche avec le bouton plus. La ligne d'ajout rapide arrive avec la section (D71).
    @ViewBuilder
    private func tasksSection(of contents: SpaceContents) -> some View {
        if !contents.tasks.isEmpty || !contents.doneTasks.isEmpty {
            Section {
                // Un appui long sur une tâche ouverte la soulève, et on la dépose où l'on veut (D101).
                // La ligne d'ajout fait partie du `ForEach` : lâchée dessus, une tâche passe en dernière (`TaskReordering.Entry`).
                ForEach(TaskReordering.entries(of: contents.tasks, includesAddRow: share?.canEdit ?? true)) { entry in
                    switch entry.kind {
                    case .task(let task):
                        if selecting.isSelecting {
                            taskRow(task).selectable(task.id, in: selecting)
                        } else {
                            taskRow(task).draggableTask(task)
                        }
                    case .trailing:
                        EmptyView()
                    case .addRow:
                        // Grisée pendant le choix, mais gardée : retirer la ligne alors qu'elle a le clavier fait planter la liste (D110).
                        QuickAddTaskRow(spaceId: spaceId, services: services)
                            .disabled(selecting.isSelecting)
                            .opacity(selecting.isSelecting ? 0.4 : 1)
                    }
                }
                .onMove { source, destination in
                    TaskReordering.move(contents.tasks, from: source, to: destination, services: services)
                }
                .dropDestination(for: TaskDragItem.self) { items, destination in
                    TaskReordering.drop(items, into: contents.tasks, at: destination, services: services)
                }
            } header: {
                Text("Tâches", bundle: .module)
            }
        }
    }

    @ViewBuilder
    private func childrenSection(of contents: SpaceContents) -> some View {
        if !contents.children.isEmpty {
            Section {
                ForEach(contents.children) { child in
                    let row = SpaceRow(
                        space: child,
                        noteCount: contents.noteCounts[child.id] ?? 0,
                        taskCount: contents.taskCounts[child.id] ?? 0
                    )
                    if selecting.isSelecting {
                        row.selectable(child.id, in: selecting)
                    } else {
                        NavigationLink(value: SpaceRoute(id: child.id)) { row }
                    }
                }
            } header: {
                Text("Dossiers", bundle: .module)
            }
        }
    }

    @ViewBuilder
    private func notesSection(of contents: SpaceContents) -> some View {
        if !contents.notes.isEmpty {
            Section {
                ForEach(contents.notes) { note in
                    if selecting.isSelecting {
                        NoteRow(note: note).selectable(note.id, in: selecting)
                    } else {
                        NavigationLink(value: note) {
                            NoteRow(note: note)
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                        .noteActions(note, services: services, moving: $moving)
                    }
                }
            } header: {
                Text("Notes", bundle: .module)
            }
        }
    }

    private func taskRow(_ task: TaskItem) -> some View {
        TaskRow(
            task: task,
            onToggle: { Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) } },
            onOpen: { editingTask = task }
        )
        .taskActions(task, services: services, moving: $moving)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            // En lecture seule, on n'ajoute rien dans le dossier (décision D113).
            if let space = model.contents?.space, share?.canEdit ?? true {
                Menu {
                    Button {
                        newNote = NoteOpening(note: Note(spaceId: spaceId), isNew: true)
                    } label: {
                        Label {
                            Text("Note", bundle: .module)
                        } icon: {
                            Image(systemName: "square.and.pencil")
                        }
                    }
                    Button {
                        creation = .task(TaskItem(spaceId: spaceId))
                    } label: {
                        Label {
                            Text("Tâche", bundle: .module)
                        } icon: {
                            Image(systemName: "checklist")
                        }
                    }
                    if space.parentId == nil {
                        Divider()
                        Button {
                            creation = .space(Space(name: "", parentId: spaceId))
                        } label: {
                            Label {
                                Text("Dossier", bundle: .module)
                            } icon: {
                                Image(systemName: "folder")
                            }
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel(Text("Ajouter", bundle: .module))
                .accessibilityIdentifier("space.add")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if let space = model.contents?.space {
                Menu {
                    if share?.canEdit ?? true {
                        Button {
                            editing = space
                        } label: {
                            Label {
                                Text("Modifier", bundle: .module)
                            } icon: {
                                Image(systemName: "pencil")
                            }
                        }
                    }
                    shareMenuButton
                    invitationLinkMenuButton
                    activityMenuButton
                    if !(model.contents?.isEmpty ?? true) {
                        Button {
                            selecting.start()
                        } label: {
                            Label {
                                Text("Sélectionner", bundle: .module)
                            } icon: {
                                Image(systemName: "checkmark.circle")
                            }
                        }
                        .accessibilityIdentifier("space.select")
                    }
                    deleteMenuButton
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(Text("Plus d'actions", bundle: .module))
            }
        }
    }
}
