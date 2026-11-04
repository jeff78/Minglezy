import MinglezyCore
import MinglezySync
import SwiftUI
import UserNotifications

/// Affiche aussi les rappels quand l'app est ouverte, sinon ils passeraient inaperçus.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

@main
struct MinglezyApp: App {
    /// Les services sont créés une seule fois, au lancement.
    /// En cas d'échec, l'app ne bascule jamais vers une base vide en silence.
    private let services: Result<AppServices, any Error>
    private let notificationDelegate = NotificationDelegate()

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
        // Les tests d'interface repartent d'une base vide, et ne touchent pas à iCloud.
        let resetData = ProcessInfo.processInfo.arguments.contains("-reset-data")
        services = Result {
            try AppServices.live(resetData: resetData) { database, attachments, reminders in
                if resetData { return NoSync() }
                return CloudKitSyncService(database: database, attachments: attachments, reminders: reminders)
            }
        }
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
