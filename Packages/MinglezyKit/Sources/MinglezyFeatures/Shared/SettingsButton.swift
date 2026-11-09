import MinglezyCore
import SwiftUI

/// « Réglages », en dernier dans le menu « … » des onglets Notes, Tâches et Dossiers (D132). La barre du haut garde ainsi
/// deux boutons au plus, comme dans les apps d'Apple.
struct SettingsMenuButton: View {
    @Binding var isPresented: Bool

    var body: some View {
        Divider()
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

extension View {
    /// La feuille des réglages, ouverte par `SettingsMenuButton`.
    func settingsSheet(isPresented: Binding<Bool>, services: AppServices) -> some View {
        sheet(isPresented: isPresented) {
            SettingsView(services: services)
        }
    }
}
