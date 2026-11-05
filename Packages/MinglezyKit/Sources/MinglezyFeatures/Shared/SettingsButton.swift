import MinglezyCore
import SwiftUI

/// L'icône des réglages. Chaque onglet la met en dernier dans sa barre du haut : elle reste donc toujours tout à droite,
/// à la même place, quels que soient les autres boutons de l'écran (D71).
struct SettingsToolbarItem: ToolbarContent {
    @Binding var isPresented: Bool

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                isPresented = true
            } label: {
                Label {
                    Text("Réglages", bundle: .module)
                } icon: {
                    Image(systemName: "gearshape")
                }
            }
            .accessibilityIdentifier("settings.open")
        }
    }
}

extension View {
    /// La feuille des réglages, ouverte par `SettingsToolbarItem`.
    func settingsSheet(isPresented: Binding<Bool>, services: AppServices) -> some View {
        sheet(isPresented: isPresented) {
            SettingsView(services: services)
        }
    }
}
