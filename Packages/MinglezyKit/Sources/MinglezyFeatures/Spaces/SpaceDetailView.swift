import MinglezyCore
import Observation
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

/// Ce qu'on peut créer dans un espace.
private enum SpaceCreation: Identifiable {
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

/// Le contenu d'un dossier : les dossiers qu'il contient, les tâches ouvertes en haut, puis les notes.
struct SpaceDetailView: View {
    let spaceId: UUID
    let services: AppServices

    @State private var model = SpaceDetailModel()
    @State private var creation: SpaceCreation?
    @State private var editing: Space?
    @State private var editingTask: TaskItem?
    @State private var moving: MoveTarget?
    /// Vrai pendant « Réorganiser » : les tâches ouvertes ont une poignée pour les glisser (D101).
    @State private var isReordering = false
    @Environment(\.dismiss) private var dismiss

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
                            Text("Appuie sur le bouton plus pour ajouter une note ou une tâche.", bundle: .module)
                        }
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
                }
            } else {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            }
        }
        .navigationTitle(model.contents?.space?.name ?? "")
        .toolbar { toolbar }
        // Avec moins de deux tâches ouvertes, il n'y a plus rien à ranger.
        .onChange(of: model.contents?.tasks.count ?? 0) { _, count in
            if count < 2 { isReordering = false }
        }
        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task { await model.observe(services.spaces, spaceId: spaceId) }
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { space in
            SpaceEditorScreen(space: space, services: services, isNew: false)
        }
        .sheet(item: $editingTask) { task in
            TaskEditorScreen(task: task, services: services, isNew: false)
        }
        .fullScreenCover(item: $creation) { creation in
            switch creation {
            case .note(let note): NewNoteScreen(note: note, services: services)
            case .task(let task): TaskEditorScreen(task: task, services: services, isNew: true)
            case .space(let space): SpaceEditorScreen(space: space, services: services, isNew: true)
            }
        }
    }

    private func content(of contents: SpaceContents, space: Space) -> some View {
        List {
            childrenSection(of: contents)
            tasksSection(of: contents)
            notesSection(of: contents)
            if !contents.doneTasks.isEmpty {
                Section {
                    ForEach(contents.doneTasks) { task in taskRow(task) }
                } header: {
                    Text("Terminées", bundle: .module)
                }
            }
        }
        .environment(\.editMode, .constant(isReordering ? .active : .inactive))
    }

    /// La partie « Tâches » n'existe qu'à partir de la première tâche : un dossier neuf n'affiche pas de section vide.
    /// Jusque-là, on ajoute une tâche avec le bouton plus. La ligne d'ajout rapide arrive avec la section (D71).
    @ViewBuilder
    private func tasksSection(of contents: SpaceContents) -> some View {
        if !contents.tasks.isEmpty || !contents.doneTasks.isEmpty {
            Section {
                ForEach(contents.tasks) { task in taskRow(task) }
                    .onMove { source, destination in move(contents.tasks, from: source, to: destination) }
                QuickAddTaskRow(spaceId: spaceId, services: services)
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
                    NavigationLink(value: SpaceRoute(id: child.id)) {
                        SpaceRow(
                            space: child,
                            noteCount: contents.noteCounts[child.id] ?? 0,
                            taskCount: contents.taskCounts[child.id] ?? 0
                        )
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
                    NavigationLink(value: note) {
                        NoteRow(note: note)
                    }
                    .noteActions(note, services: services, moving: $moving)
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

    /// Glisse une tâche ouverte à sa nouvelle place et l'enregistre (D101).
    private func move(_ tasks: [TaskItem], from source: IndexSet, to destination: Int) {
        guard let first = source.first, tasks.indices.contains(first) else { return }
        var ordered = tasks
        ordered.move(fromOffsets: source, toOffset: destination)
        let moved = tasks[first].id
        Task { try? await services.tasks.reorder(orderedIds: ordered.map(\.id), moved: moved) }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isReordering {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    isReordering = false
                } label: {
                    Text("OK", bundle: .module)
                }
                .accessibilityIdentifier("space.reorder.done")
            }
        } else {
            addAndMoreToolbar
        }
    }

    @ToolbarContentBuilder
    private var addAndMoreToolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if let space = model.contents?.space {
                Menu {
                    Button {
                        creation = .note(Note(spaceId: spaceId))
                    } label: {
                        Label {
                            Text("Note", bundle: .module)
                        } icon: {
                            Image(systemName: "note.text")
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
                    Button {
                        editing = space
                    } label: {
                        Label {
                            Text("Modifier", bundle: .module)
                        } icon: {
                            Image(systemName: "pencil")
                        }
                    }
                    if (model.contents?.tasks.count ?? 0) > 1 {
                        Button {
                            isReordering = true
                        } label: {
                            Label {
                                Text("Réorganiser les tâches", bundle: .module)
                            } icon: {
                                Image(systemName: "arrow.up.arrow.down")
                            }
                        }
                        .accessibilityIdentifier("space.reorder")
                    }
                    Button(role: .destructive) {
                        Task {
                            try? await services.spaces.trash(id: spaceId)
                            dismiss()
                        }
                    } label: {
                        Label {
                            Text("Supprimer", bundle: .module)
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
    }
}
