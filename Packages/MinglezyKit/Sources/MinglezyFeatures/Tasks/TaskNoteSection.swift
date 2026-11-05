import MinglezyCore
import SwiftUI

/// La note liée à une tâche dans son éditeur (D65). On peut en ajouter une, l'ouvrir ou la détacher.
/// La note reste une note ordinaire : détacher ou supprimer la tâche ne la supprime pas.
struct TaskNoteSection: View {
    @Bindable var model: TaskEditorModel
    let services: AppServices

    @State private var linked: Note?
    @State private var hasLoaded = false
    @State private var showsAddChoice = false
    /// La note qu'on vient d'ajouter et qui est ouverte. L'écran de la tâche la présente : une destination de navigation
    /// déclarée dans une ligne de formulaire n'est pas toujours vue par la pile.
    @Binding var creating: Note?
    /// Vrai quand la feuille « Lier une note » est ouverte. L'écran de la tâche la présente, comme la note en création.
    @Binding var showsPicker: Bool

    var body: some View {
        Section {
            if let linked {
                NavigationLink {
                    NoteEditorView(note: linked, services: services)
                } label: {
                    Label {
                        Text(NoteSummary(note: linked).title)
                            .adaptiveLineLimit(1)
                    } icon: {
                        Image(systemName: "note.text")
                    }
                }
                .accessibilityIdentifier("task.note.open")
                Button(role: .destructive) {
                    model.sourceNoteId = nil
                } label: {
                    Label {
                        Text("Détacher la note", bundle: .module)
                    } icon: {
                        Image(systemName: "link.badge.minus")
                    }
                }
                .accessibilityIdentifier("task.note.detach")
            } else if hasLoaded {
                Button {
                    showsAddChoice = true
                } label: {
                    Label {
                        Text("Ajouter une note", bundle: .module)
                    } icon: {
                        Image(systemName: "note.text.badge.plus")
                    }
                }
                .confirmationDialog(Text("Ajouter une note", bundle: .module), isPresented: $showsAddChoice, titleVisibility: .visible) {
                    Button {
                        let note = Note(spaceId: model.spaceId)
                        model.sourceNoteId = note.id
                        creating = note
                    } label: {
                        Text("Nouvelle note", bundle: .module)
                    }
                    Button {
                        showsPicker = true
                    } label: {
                        Text("Choisir une note existante", bundle: .module)
                    }
                    Button(role: .cancel) {
                    } label: {
                        Text("Annuler", bundle: .module)
                    }
                }
                .accessibilityIdentifier("task.note.add")
            } else {
                // Une section sans ligne n'exécute jamais son `.task` : on garde toujours un contenu pendant le chargement.
                Color.clear.frame(height: 1)
            }
        }
        .task(id: model.sourceNoteId) { await load() }
        .onChange(of: creating) { _, note in
            guard note == nil, let id = model.sourceNoteId else { return }
            // Au retour d'une note qu'on n'a pas écrite, elle n'existe pas : la tâche ne pointe plus vers rien.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                if (try? await services.notes.note(id: id)) == nil, model.sourceNoteId == id {
                    model.sourceNoteId = nil
                }
                await load()
            }
        }
    }

    private func load() async {
        defer { hasLoaded = true }
        guard let id = model.sourceNoteId else {
            linked = nil
            return
        }
        let note = try? await services.notes.note(id: id)
        linked = note.flatMap { $0.deletedAt == nil ? $0 : nil }
    }
}
