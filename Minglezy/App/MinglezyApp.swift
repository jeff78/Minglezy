import MinglezyAI
import MinglezyCore
import MinglezyStore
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
        let arguments = ProcessInfo.processInfo.arguments
        let resetData = arguments.contains("-reset-data")
        services = Result {
            try AppServices.live(
                resetData: resetData,
                entitlements: Self.makeEntitlements(arguments),
                taskExtractor: Self.makeTaskExtractor(arguments)
            ) { database, attachments, reminders in
                if resetData { return NoSync() }
                return CloudKitSyncService(database: database, attachments: attachments, reminders: reminders)
            }
        }
    }

    /// Minglezy Plus vient de l'App Store. `-fake-plus` et `-fake-plus-off` fixent l'état pour les tests d'interface,
    /// qui ne doivent pas dépendre de ce que le simulateur garde des achats de test.
    private static func makeEntitlements(_ arguments: [String]) -> any EntitlementProviding {
        if arguments.contains("-fake-plus") { return ManualEntitlements(active: true) }
        if arguments.contains("-fake-plus-off") { return ManualEntitlements(active: false) }
        return EntitlementService()
    }

    /// L'IA vient du modèle de l'iPhone. `-fake-ai` et `-fake-ai-off` la remplacent par des réponses fixes dans les tests.
    private static func makeTaskExtractor(_ arguments: [String]) -> any TaskExtracting {
        if arguments.contains("-fake-ai") {
            return CannedTaskExtractor(
                tasks: [
                    ExtractedTask(title: "Envoyer le devis au client", dueDate: nil),
                    ExtractedTask(title: "Réserver la salle de réunion"),
                ]
            )
        }
        if arguments.contains("-fake-ai-off") {
            return CannedTaskExtractor(tasks: [], availability: .notEnabled)
        }
        return OnDeviceTaskExtractor()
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
