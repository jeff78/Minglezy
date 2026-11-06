import MinglezyCore
import SwiftUI

/// Une note ou une tâche qu'on veut ranger dans un espace.
enum MoveTarget: Identifiable {
    case note(Note)
    case task(TaskItem)

    var id: UUID {
        switch self {
        case .note(let note): note.id
        case .task(let task): task.id
        }
    }

    var spaceId: UUID? {
        switch self {
        case .note(let note): note.spaceId
        case .task(let task): task.spaceId
        }
    }
}

private struct MoveSheetModifier: ViewModifier {
    @Binding var target: MoveTarget?
    let services: AppServices
    @State private var moves = 0

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(.success, trigger: moves)
            .sheet(item: $target) { item in
                SpacePickerSheet(services: services, currentSpaceId: item.spaceId) { spaceId in
                    Task {
                        switch item {
                        case .note(let note): try? await services.notes.move(id: note.id, to: spaceId)
                        case .task(let task): try? await services.tasks.move(id: task.id, to: spaceId)
                        }
                        moves += 1
                    }
                }
            }
    }
}

extension View {
    /// Présente le choix de l'espace quand `target` reçoit une note ou une tâche, puis la range.
    func moveSheet(_ target: Binding<MoveTarget?>, services: AppServices) -> some View {
        modifier(MoveSheetModifier(target: target, services: services))
    }

    /// Balayages et menu contextuel d'une note : un balayage complet vers la droite propose de la ranger.
    func noteActions(_ note: Note, services: AppServices, moving: Binding<MoveTarget?>) -> some View {
        modifier(NoteActionsModifier(note: note, services: services, moving: moving))
    }

    /// Balayages et menu contextuel d'une tâche.
    func taskActions(_ task: TaskItem, services: AppServices, moving: Binding<MoveTarget?>) -> some View {
        modifier(TaskActionsModifier(task: task, services: services, moving: moving))
    }
}

private func favoriteLabel(_ isFavorite: Bool) -> some View {
    Label {
        isFavorite ? Text("Retirer des favoris", bundle: .module) : Text("Ajouter aux favoris", bundle: .module)
    } icon: {
        Image(systemName: isFavorite ? "star.slash" : "star")
    }
}

private func pinLabel(_ isPinned: Bool) -> some View {
    Label {
        isPinned ? Text("Désépingler", bundle: .module) : Text("Épingler", bundle: .module)
    } icon: {
        Image(systemName: isPinned ? "pin.slash" : "pin")
    }
}

private var duplicateLabel: some View {
    Label {
        Text("Dupliquer", bundle: .module)
    } icon: {
        Image(systemName: "plus.square.on.square")
    }
}

private var moveLabel: some View {
    Label {
        Text("Ranger dans", bundle: .module)
    } icon: {
        Image(systemName: "folder")
    }
}

private var deleteLabel: some View {
    Label {
        Text("Supprimer", bundle: .module)
    } icon: {
        Image(systemName: "trash")
    }
}

private struct NoteActionsModifier: ViewModifier {
    let note: Note
    let services: AppServices
    @Binding var moving: MoveTarget?

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    Task { try? await services.notes.trash(id: note.id) }
                } label: {
                    deleteLabel
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    moving = .note(note)
                } label: {
                    moveLabel
                }
                .tint(.indigo)
                Button {
                    Task { try? await services.notes.setFavorite(!note.isFavorite, id: note.id) }
                } label: {
                    pinLabel(note.isFavorite)
                }
                .tint(.orange)
            }
            .contextMenu {
                Button {
                    moving = .note(note)
                } label: {
                    moveLabel
                }
                Button {
                    Task { try? await services.notes.setFavorite(!note.isFavorite, id: note.id) }
                } label: {
                    pinLabel(note.isFavorite)
                }
                Button {
                    Task { try? await services.notes.duplicate(id: note.id) }
                } label: {
                    duplicateLabel
                }
                Button(role: .destructive) {
                    Task { try? await services.notes.trash(id: note.id) }
                } label: {
                    deleteLabel
                }
            }
    }
}

private struct TaskActionsModifier: ViewModifier {
    let task: TaskItem
    let services: AppServices
    @Binding var moving: MoveTarget?

    private var isDone: Bool { task.status == .done }

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    Task { try? await services.tasks.trash(id: task.id) }
                } label: {
                    deleteLabel
                }
                Button {
                    toggleDone()
                } label: {
                    Label {
                        isDone ? Text("Rouvrir", bundle: .module) : Text("Terminer", bundle: .module)
                    } icon: {
                        Image(systemName: isDone ? "arrow.uturn.backward" : "checkmark")
                    }
                }
                .tint(.green)
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    moving = .task(task)
                } label: {
                    moveLabel
                }
                .tint(.indigo)
                Button {
                    Task { try? await services.tasks.setFavorite(!task.isFavorite, id: task.id) }
                } label: {
                    favoriteLabel(task.isFavorite)
                }
                .tint(.yellow)
            }
            .contextMenu {
                Button {
                    moving = .task(task)
                } label: {
                    moveLabel
                }
                Button {
                    Task { try? await services.tasks.setFavorite(!task.isFavorite, id: task.id) }
                } label: {
                    favoriteLabel(task.isFavorite)
                }
                Button(role: .destructive) {
                    Task { try? await services.tasks.trash(id: task.id) }
                } label: {
                    deleteLabel
                }
            }
    }

    private func toggleDone() {
        Task { try? await services.tasks.setDone(!isDone, id: task.id) }
    }
}
