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
    case photo(Note)
    case task(TaskItem)
    case space(Space)

    var id: UUID {
        switch self {
        case .note(let note), .photo(let note): note.id
        case .task(let task): task.id
        case .space(let space): space.id
        }
    }
}

/// Le contenu d'un dossier ou d'un projet : les espaces qu'il contient, les tâches ouvertes en haut, puis les notes.
struct SpaceDetailView: View {
    let spaceId: UUID
    let services: AppServices

    @State private var model = SpaceDetailModel()
    @State private var creation: SpaceCreation?
    @State private var editing: Space?
    @State private var editingTask: TaskItem?
    @State private var moving: MoveTarget?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if let contents = model.contents {
                if let space = contents.space {
                    content(of: contents, space: space)
                } else {
                    ContentUnavailableView {
                        Label {
                            Text("Cet espace n'existe plus.", bundle: .module)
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
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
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
            case .photo(let note): NewNoteScreen(note: note, services: services, startWithPhoto: true)
            case .task(let task): TaskEditorScreen(task: task, services: services, isNew: true)
            case .space(let space): SpaceEditorScreen(space: space, services: services, isNew: true)
            }
        }
    }

    private var subtitle: Text {
        guard let space = model.contents?.space, space.kind == .project, space.status == .done else { return Text("") }
        return Text("Projet terminé", bundle: .module)
    }

    @ViewBuilder
    private func content(of contents: SpaceContents, space: Space) -> some View {
        if contents.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("Rien ici pour l'instant", bundle: .module)
                } icon: {
                    Image(systemName: space.symbolName)
                }
            } description: {
                Text("Touche le bouton plus pour ajouter une note ou une tâche.", bundle: .module)
            }
        } else {
            List {
                childrenSection(of: contents)
                if !contents.tasks.isEmpty {
                    Section {
                        ForEach(contents.tasks) { task in taskRow(task) }
                    } header: {
                        Text("Tâches", bundle: .module)
                    }
                }
                notesSection(of: contents)
                if !contents.doneTasks.isEmpty {
                    Section {
                        ForEach(contents.doneTasks) { task in taskRow(task) }
                    } header: {
                        Text("Terminées", bundle: .module)
                    }
                }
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
                Text("Dossiers et projets", bundle: .module)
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

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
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
                    Button {
                        creation = .photo(Note(spaceId: spaceId))
                    } label: {
                        Label {
                            Text("Photo", bundle: .module)
                        } icon: {
                            Image(systemName: "photo")
                        }
                    }
                    if space.kind == .folder, space.parentId == nil {
                        Divider()
                        Button {
                            creation = .space(Space(kind: .folder, name: "", parentId: spaceId))
                        } label: {
                            Label {
                                Text("Dossier", bundle: .module)
                            } icon: {
                                Image(systemName: "folder")
                            }
                        }
                        Button {
                            creation = .space(Space(kind: .project, name: "", parentId: spaceId))
                        } label: {
                            Label {
                                Text("Projet", bundle: .module)
                            } icon: {
                                Image(systemName: "target")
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
                    if space.kind == .project {
                        Button {
                            var updated = space
                            updated.status = space.status == .done ? .active : .done
                            updated.updatedAt = .now
                            Task { try? await services.spaces.save(updated) }
                        } label: {
                            Label {
                                space.status == .done
                                    ? Text("Rouvrir le projet", bundle: .module)
                                    : Text("Terminer le projet", bundle: .module)
                            } icon: {
                                Image(systemName: space.status == .done ? "arrow.uturn.backward" : "checkmark.circle")
                            }
                        }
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
