import MinglezyCore
import Observation
import SwiftUI

/// Une note à pousser dans la pile de navigation : neuve, avec le clavier ouvert, ou déjà enregistrée.
///
/// Une note neuve s'ouvre comme les autres, dans la pile, avec le bouton de retour (décision D131). Elle n'est plus
/// présentée par-dessus l'app.
public struct NoteOpening: Hashable, Identifiable {
    public let note: Note
    public let isNew: Bool
    public var id: UUID { note.id }

    public init(note: Note, isNew: Bool) {
        self.note = note
        self.isNew = isNew
    }
}

/// Ce que l'app demande d'ouvrir depuis l'extérieur d'un écran : la première note après la bienvenue, un lien
/// `minglezy://note/…`, un document reçu d'une autre app. L'onglet Notes pousse la note dans sa pile.
@MainActor
@Observable
public final class NoteOpener {
    public private(set) var request: NoteOpening?

    public init() {}

    public func open(_ note: Note, isNew: Bool) {
        request = NoteOpening(note: note, isNew: isNew)
    }

    /// L'onglet Notes prend la demande : elle n'est servie qu'une fois.
    func take() -> NoteOpening? {
        defer { request = nil }
        return request
    }
}

extension View {
    /// Pousse la note choisie dans la pile, avec le clavier ouvert si elle est neuve.
    func noteOpening(_ opening: Binding<NoteOpening?>, services: AppServices) -> some View {
        navigationDestination(item: opening) { opening in
            NoteEditorView(note: opening.note, services: services, isNew: opening.isNew, autofocus: opening.isNew)
        }
    }

    /// Le bandeau de suggestion, en bas de l'écran racine d'un onglet, juste au-dessus de la barre d'onglets.
    public func suggestionBanner(_ center: SuggestionCenter, services: AppServices) -> some View {
        overlay(alignment: .bottom) {
            SuggestionBanner(center: center, services: services)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
    }
}

/// Le bouton qui écrit une nouvelle note, en haut à droite, comme dans Notes (décision D131). Un appui long propose
/// aussi une tâche.
struct NewNoteToolbarItem: ToolbarContent {
    let onNote: () -> Void
    let onTask: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                CreationMenuItems(onNote: onNote, onTask: onTask)
            } label: {
                Label {
                    Text("Nouvelle note", bundle: .module)
                } icon: {
                    Image(systemName: "square.and.pencil")
                }
            } primaryAction: {
                onNote()
            }
            .accessibilityIdentifier("create.note")
        }
    }
}

/// Le bouton qui ajoute une tâche, en haut à droite de l'onglet Tâches. Un appui long propose aussi une note.
struct NewTaskToolbarItem: ToolbarContent {
    let onNote: () -> Void
    let onTask: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                CreationMenuItems(onNote: onNote, onTask: onTask)
            } label: {
                Label {
                    Text("Nouvelle tâche", bundle: .module)
                } icon: {
                    Image(systemName: "plus")
                }
            } primaryAction: {
                onTask()
            }
            .accessibilityIdentifier("create.task")
        }
    }
}

/// Le choix entre note et tâche, dans l'appui long des boutons de création.
private struct CreationMenuItems: View {
    let onNote: () -> Void
    let onTask: () -> Void

    var body: some View {
        Button(action: onNote) {
            Label {
                Text("Note", bundle: .module)
            } icon: {
                Image(systemName: "square.and.pencil")
            }
        }
        Button(action: onTask) {
            Label {
                Text("Tâche", bundle: .module)
            } icon: {
                Image(systemName: "checklist")
            }
        }
    }
}
