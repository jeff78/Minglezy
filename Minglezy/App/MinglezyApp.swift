import MinglezyCore
import SwiftUI

@main
struct MinglezyApp: App {
    /// La base est ouverte une seule fois, au lancement.
    /// En cas d'échec, l'app ne bascule jamais vers une base vide en silence.
    private let database: Result<AppDatabase, any Error>

    init() {
        database = Result { try AppDatabase.openShared() }
    }

    var body: some Scene {
        WindowGroup {
            switch database {
            case .success:
                RootView()
            case .failure:
                DatabaseErrorView()
            }
        }
    }
}
