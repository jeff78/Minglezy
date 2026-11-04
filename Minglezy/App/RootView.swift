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
                NavigationStack { SpacesView(services: services).createButton(for: .space) { creation = $0 } }
            }
            Tab("Recherche", systemImage: "magnifyingglass", role: .search) {
                NavigationStack { SearchView(services: services) }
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
            case .space(let space):
                SpaceEditorScreen(space: space, services: services, isNew: true)
            }
        }
        .task {
            // Ce qui est à la corbeille depuis plus de 30 jours disparaît pour de bon.
            _ = try? await services.trash.purgeExpired()
        }
        .task {
            // La synchronisation tourne en arrière-plan : l'app n'attend jamais iCloud pour s'afficher.
            await services.sync.start()
        }
    }
}

/// Ce que l'utilisateur veut créer avec le bouton plus.
enum Creation: Identifiable {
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

/// Ce que le bouton plus propose, selon l'onglet où l'on se trouve.
enum CreationTarget {
    /// Un appui crée une note, un appui long propose aussi une tâche ou une photo.
    case note
    /// Un appui crée une tâche, un appui long propose aussi une note ou une photo.
    case task
    /// Un appui ouvre le choix entre un dossier et un projet.
    case space
}

extension View {
    /// Bouton rond flottant dans le coin bas droit, à portée du pouce.
    fileprivate func createButton(
        for target: CreationTarget = .note,
        _ onCreate: @escaping (Creation) -> Void
    ) -> some View {
        overlay(alignment: .bottomTrailing) {
            CreateButton(target: target, onCreate: onCreate)
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .padding(.trailing, 20)
                .padding(.bottom, 12)
        }
    }
}

private struct CreateButton: View {
    let target: CreationTarget
    let onCreate: (Creation) -> Void

    var body: some View {
        switch target {
        case .space:
            Menu {
                Button {
                    onCreate(.space(Space(kind: .folder, name: "")))
                } label: {
                    Label("Dossier", systemImage: "folder")
                }
                Button {
                    onCreate(.space(Space(kind: .project, name: "")))
                } label: {
                    Label("Projet", systemImage: "target")
                }
            } label: {
                plus
            }
        case .note, .task:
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
                plus
            } primaryAction: {
                onCreate(target == .task ? .task(TaskItem()) : .note(Note()))
            }
        }
    }

    private var plus: some View {
        Label {
            switch target {
            case .note: Text("Nouvelle note")
            case .task: Text("Nouvelle tâche")
            case .space: Text("Nouvel espace")
            }
        } icon: {
            Image(systemName: "plus")
        }
        .labelStyle(.iconOnly)
        .font(.title2.weight(.semibold))
        .frame(width: 44, height: 44)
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
