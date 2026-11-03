import MinglezyFeatures
import SwiftUI

/// Les quatre onglets de l'app (brief, section 10).
struct RootView: View {
    var body: some View {
        TabView {
            Tab("Accueil", systemImage: "house") {
                NavigationStack { HomeView() }
            }
            Tab("Tâches", systemImage: "checklist") {
                NavigationStack { TasksView() }
            }
            Tab("Espaces", systemImage: "folder") {
                NavigationStack { SpacesView() }
            }
            Tab("Recherche", systemImage: "magnifyingglass", role: .search) {
                NavigationStack { SearchView() }
            }
        }
    }
}

/// Affiché si la base locale ne peut pas être ouverte.
struct DatabaseErrorView: View {
    var body: some View {
        ContentUnavailableView(
            "Minglezy n'arrive pas à ouvrir vos données",
            systemImage: "exclamationmark.triangle",
            description: Text(
                "Vos notes sont toujours sur cet iPhone. Fermez l'app puis rouvrez-la, et redémarrez l'iPhone si le problème continue."
            )
        )
    }
}

#Preview {
    RootView()
}
