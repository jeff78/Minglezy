import MinglezyCore
import MinglezyFeatures
import SwiftUI

/// Les quatre onglets de l'app (brief, section 10), avec le bouton de création toujours visible.
struct RootView: View {
    let services: AppServices
    @State private var draft: Note?

    var body: some View {
        TabView {
            Tab("Accueil", systemImage: "house") {
                NavigationStack { HomeView(services: services).createNoteButton { draft = Note() } }
            }
            Tab("Tâches", systemImage: "checklist") {
                NavigationStack { TasksView().createNoteButton { draft = Note() } }
            }
            Tab("Espaces", systemImage: "folder") {
                NavigationStack { SpacesView().createNoteButton { draft = Note() } }
            }
            Tab("Recherche", systemImage: "magnifyingglass", role: .search) {
                NavigationStack { SearchView() }
            }
        }
        .fullScreenCover(item: $draft) { note in
            NewNoteScreen(note: note, services: services)
        }
    }
}

extension View {
    /// Bouton rond flottant dans le coin bas droit, à portée du pouce.
    fileprivate func createNoteButton(action: @escaping () -> Void) -> some View {
        overlay(alignment: .bottomTrailing) {
            Button(action: action) {
                Label("Nouvelle note", systemImage: "plus")
                    .labelStyle(.iconOnly)
                    .font(.title2.weight(.semibold))
                    .frame(width: 44, height: 44)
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
