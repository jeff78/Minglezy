import MinglezyCore
import SwiftUI

@main
struct MinglezyApp: App {
    /// Les services sont créés une seule fois, au lancement.
    /// En cas d'échec, l'app ne bascule jamais vers une base vide en silence.
    private let services: Result<AppServices, any Error>

    init() {
        // Les tests d'interface repartent d'une base vide.
        let resetData = ProcessInfo.processInfo.arguments.contains("-reset-data")
        services = Result { try AppServices.live(resetData: resetData) }
    }

    var body: some Scene {
        WindowGroup {
            switch services {
            case .success(let services):
                RootView(services: services)
            case .failure:
                DatabaseErrorView()
            }
        }
    }
}
