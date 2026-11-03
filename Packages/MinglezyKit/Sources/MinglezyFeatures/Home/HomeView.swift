import SwiftUI

/// Accueil : notes récentes, tâches du jour et favoris (contenu au jalon 1).
public struct HomeView: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView {
            Label {
                Text("Tout commence ici", bundle: .module)
            } icon: {
                Image(systemName: "house")
            }
        } description: {
            Text("Vos notes récentes, vos tâches du jour et vos favoris apparaîtront ici.", bundle: .module)
        }
        .navigationTitle(Text("Accueil", bundle: .module))
    }
}

#Preview {
    NavigationStack { HomeView() }
}
