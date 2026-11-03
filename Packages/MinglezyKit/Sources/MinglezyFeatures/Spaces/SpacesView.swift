import SwiftUI

/// Dossiers et projets (contenu au jalon 3).
public struct SpacesView: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView {
            Label {
                Text("Aucun espace", bundle: .module)
            } icon: {
                Image(systemName: "folder")
            }
        } description: {
            Text("Rangez vos notes dans des dossiers et suivez vos projets ici.", bundle: .module)
        }
        .navigationTitle(Text("Espaces", bundle: .module))
    }
}

#Preview {
    NavigationStack { SpacesView() }
}
