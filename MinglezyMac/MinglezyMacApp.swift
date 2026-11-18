import SwiftUI
import MinglezyKit

@main
struct MinglezyMacApp: App {
    // On initialisera le coordinator global ici
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowStyle(.titleBarOverlay) // Pour un look moderne sans bordure supérieure si possible
    }
}
