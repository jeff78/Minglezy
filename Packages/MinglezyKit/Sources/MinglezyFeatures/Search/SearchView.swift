import SwiftUI

/// Recherche plein texte dans les notes et les tâches (moteur au jalon 4).
public struct SearchView: View {
    @State private var query = ""

    public init() {}

    public var body: some View {
        Group {
            if query.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Retrouve tout", bundle: .module)
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                } description: {
                    Text("Cherche un mot dans tes notes et tes tâches, même sans connexion.", bundle: .module)
                }
            } else {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle(Text("Recherche", bundle: .module))
        .searchable(text: $query, prompt: Text("Notes et tâches", bundle: .module))
    }
}

#Preview {
    NavigationStack { SearchView() }
}
