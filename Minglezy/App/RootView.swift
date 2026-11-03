import MinglezyCore
import MinglezyFeatures
import SwiftUI

/// Les quatre onglets de l'app (brief, section 10), avec le bouton de création toujours visible.
struct RootView: View {
    let services: AppServices
    @State private var creation: Creation?

    var body: some View {
        TabView {
            Tab("Accueil", systemImage: "house") {
                NavigationStack { HomeView(services: services).createButton { creation = $0 } }
            }
            Tab("Tâches", systemImage: "checklist") {
                NavigationStack { TasksView(services: services).createButton(for: .task) { creation = $0 } }
            }
            Tab("Espaces", systemImage: "folder") {
                NavigationStack { SpacesView().createButton { creation = $0 } }
            }
            Tab("Recherche", systemImage: "magnifyingglass", role: .search) {
                NavigationStack { SearchView() }
            }
        }
        .fullScreenCover(item: $creation) { creation in
            switch creation {
            case .note(let note):
                NewNoteScreen(note: note, services: services)
            case .photo(let note):
                NewNoteScreen(note: note, services: services, startWithPhoto: true)
            case .task(let task):
                TaskEditorScreen(task: task, services: services, isNew: true)
            }
        }
    }
}

/// Ce que l'utilisateur veut créer avec le bouton plus.
enum Creation: Identifiable {
    case note(Note)
    case photo(Note)
    case task(TaskItem)

    var id: UUID {
        switch self {
        case .note(let note), .photo(let note): note.id
        case .task(let task): task.id
        }
    }
}

/// Ce qu'un simple appui sur le bouton plus crée, selon l'onglet où l'on se trouve.
enum CreationTarget {
    case note
    case task
}

extension View {
    /// Bouton rond flottant dans le coin bas droit, à portée du pouce.
    /// Un appui crée ce que l'onglet appelle : une note partout, une tâche dans l'onglet Tâches.
    /// Un appui long propose aussi les autres choix.
    fileprivate func createButton(
        for target: CreationTarget = .note,
        _ onCreate: @escaping (Creation) -> Void
    ) -> some View {
        overlay(alignment: .bottomTrailing) {
            Menu {
                Button {
                    onCreate(.note(Note()))
                } label: {
                    Label("Note", systemImage: "note.text")
                }
                Button {
                    onCreate(.task(TaskItem()))
                } label: {
                    Label("Tâche", systemImage: "checklist")
                }
                Button {
                    onCreate(.photo(Note()))
                } label: {
                    Label("Photo", systemImage: "photo")
                }
            } label: {
                Label {
                    switch target {
                    case .note: Text("Nouvelle note")
                    case .task: Text("Nouvelle tâche")
                    }
                } icon: {
                    Image(systemName: "plus")
                }
                .labelStyle(.iconOnly)
                .font(.title2.weight(.semibold))
                .frame(width: 44, height: 44)
            } primaryAction: {
                switch target {
                case .note: onCreate(.note(Note()))
                case .task: onCreate(.task(TaskItem()))
                }
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .controlSize(.large)
            .padding(.trailing, 20)
            .padding(.bottom, 12)
        }
    }
}

/// Affiché si la base locale ne peut pas être ouverte.
struct DatabaseErrorView: View {
    var body: some View {
        ContentUnavailableView(
            "Minglezy n'arrive pas à ouvrir tes données",
            systemImage: "exclamationmark.triangle",
            description: Text(
                "Tes notes sont toujours sur cet iPhone. Ferme l'app puis rouvre-la, et redémarre l'iPhone si le problème continue."
            )
        )
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        RootView(services: services)
    }
}
