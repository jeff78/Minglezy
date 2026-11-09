import MinglezyCore
import SwiftUI

/// Une note ou une tâche qu'on veut ranger dans un espace.
enum MoveTarget: Identifiable {
    case note(id: UUID, spaceId: UUID?)
    /// Plusieurs notes choisies d'un coup dans une liste (décision D80).
    case notes([UUID])
    case task(TaskItem)

    var id: UUID {
        switch self {
        case .note(let id, _): id
        case .notes(let ids): ids.first ?? UUID()
        case .task(let task): task.id
        }
    }

    /// Le dossier actuel, quand il est connu et commun : sert à cocher son choix dans la feuille.
    var spaceId: UUID? {
        switch self {
        case .note(_, let spaceId): spaceId
        case .notes: nil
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
                        case .note(let id, _): try? await services.notes.move(id: id, to: spaceId)
                        case .notes(let ids): try? await services.notes.move(ids: ids, to: spaceId)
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
        modifier(NoteActionsModifier(
            subject: NoteActionSubject(id: note.id, spaceId: note.spaceId, isFavorite: note.isFavorite),
            services: services,
            moving: moving
        ))
    }

    /// La même chose pour une note vue dans une liste (`NoteListItem`).
    func noteActions(_ item: NoteListItem, services: AppServices, moving: Binding<MoveTarget?>) -> some View {
        modifier(NoteActionsModifier(
            subject: NoteActionSubject(id: item.id, spaceId: item.spaceId, isFavorite: item.isFavorite),
            services: services,
            moving: moving
        ))
    }

    /// Balayages et menu contextuel d'une tâche.
    func taskActions(_ task: TaskItem, services: AppServices, moving: Binding<MoveTarget?>) -> some View {
        modifier(TaskActionsModifier(task: task, services: services, moving: moving))
    }
}

/// Une tâche « signalée », comme dans Rappels (D135). Le champ reste `isFavorite` dans la base.
private func favoriteLabel(_ isFavorite: Bool) -> some View {
    Label {
        isFavorite ? Text("Retirer le signalement", bundle: .module) : Text("Signaler", bundle: .module)
    } icon: {
        Image(systemName: isFavorite ? "flag.slash" : "flag")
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

/// Ce qu'il faut savoir d'une note pour agir dessus, qu'on l'ait en entier ou en liste.
struct NoteActionSubject {
    let id: UUID
    let spaceId: UUID?
    let isFavorite: Bool
}

private struct NoteActionsModifier: ViewModifier {
    let subject: NoteActionSubject
    let services: AppServices
    @Binding var moving: MoveTarget?

    func body(content: Content) -> some View {
        content
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    Task { await services.discardNotes(ids: [subject.id]) }
                } label: {
                    deleteLabel
                }
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    moving = .note(id: subject.id, spaceId: subject.spaceId)
                } label: {
                    moveLabel
                }
                .tint(.indigo)
                Button {
                    Task { try? await services.notes.setFavorite(!subject.isFavorite, id: subject.id) }
                } label: {
                    pinLabel(subject.isFavorite)
                }
                .tint(.orange)
            }
            .contextMenu {
                Button {
                    moving = .note(id: subject.id, spaceId: subject.spaceId)
                } label: {
                    moveLabel
                }
                Button {
                    Task { try? await services.notes.setFavorite(!subject.isFavorite, id: subject.id) }
                } label: {
                    pinLabel(subject.isFavorite)
                }
                Button {
                    Task { try? await services.notes.duplicate(id: subject.id) }
                } label: {
                    duplicateLabel
                }
                Button(role: .destructive) {
                    Task { await services.discardNotes(ids: [subject.id]) }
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
                .tint(.orange)
            }
            // L'appui long propose le menu, pour une tâche ouverte comme pour une terminée (D112). Sur une tâche ouverte, il garde aussi son
            // premier rôle : le doigt qui bouge après la levée de la ligne la glisse (D101).
            .contextMenu { menu }
    }

    @ViewBuilder
    private var menu: some View {
        Button {
            toggleDone()
        } label: {
            Label {
                isDone ? Text("Rouvrir", bundle: .module) : Text("Terminer", bundle: .module)
            } icon: {
                Image(systemName: isDone ? "arrow.uturn.backward" : "checkmark")
            }
        }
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

    private func toggleDone() {
        Task { try? await services.tasks.setDone(!isDone, id: task.id) }
    }
}
