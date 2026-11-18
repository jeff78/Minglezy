import SwiftUI
import MinglezyCore

@main
struct MinglezyMacApp: App {
    // On initialisera le coordinator global ici
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .defaultSize(width: 1100, height: 700)
    }
}
