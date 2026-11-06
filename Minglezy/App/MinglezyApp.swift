import MinglezyAI
import MinglezyCore
import MinglezyFeatures
import MinglezyStore
import MinglezySync
import SwiftUI
import UserNotifications

/// Les arguments de lancement réservés aux tests (décision D41), lus seulement dans les versions de développement.
///
/// Dans l'app publiée, ils ne doivent rien pouvoir faire : `-fake-plus` ouvrirait Minglezy Plus sans abonnement,
/// `-reset-data` effacerait toutes les notes et `-demo-data` mêlerait des données d'exemple à celles de l'utilisateur,
/// qui partiraient vers son iCloud. Une app iPhone peut être lancée avec des arguments sur un Mac à puce Apple,
/// donc il ne suffit pas qu'un utilisateur ne les connaisse pas : en Release, l'app ne lit jamais ses arguments.
enum TestLaunch {
    static let arguments: [String] = {
        #if DEBUG
            ProcessInfo.processInfo.arguments
        #else
            []
        #endif
    }()

    static func contains(_ argument: String) -> Bool {
        arguments.contains(argument)
    }
}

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
        // Les tests d'interface repartent d'une base vide, et ne touchent pas à iCloud. Jamais dans l'app publiée.
        let arguments = TestLaunch.arguments
        let resetData = arguments.contains("-reset-data")
        // L'affichage liste ou calendrier est retenu d'un lancement à l'autre : les tests repartent de la liste.
        if resetData { TasksViewMode.reset() }
        services = Result {
            try AppServices.live(
                resetData: resetData,
                entitlements: Self.makeEntitlements(arguments),
                taskExtractor: Self.makeTaskExtractor(arguments),
                biometrics: Self.makeBiometrics(arguments)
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

    /// Face ID et Touch ID viennent du Trousseau de l'iPhone. `-fake-biometrics` les remplace par une reconnaissance simulée qui réussit
    /// toujours, pour les tests d'interface : le simulateur n'a pas de visage ou d'empreinte enregistrés.
    private static func makeBiometrics(_ arguments: [String]) -> any BiometricKeyStoring {
        if arguments.contains("-fake-biometrics") { return ManualBiometrics() }
        return KeychainBiometricKeyStore()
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
