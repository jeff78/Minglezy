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
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var invitations = InvitationCenter.shared

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
        // Les tests d'interface repartent d'une base vide, et ne touchent pas à iCloud. Jamais dans l'app publiée.
        let arguments = TestLaunch.arguments
        let resetData = arguments.contains("-reset-data")
        // L'affichage des tâches et des notes est retenu d'un lancement à l'autre : les tests repartent toujours du même (D108).
        if resetData { DisplayDefaults.resetForTests(factory: arguments.contains("-factory-settings")) }
        services = Result {
            try AppServices.live(
                resetData: resetData,
                entitlements: Self.makeEntitlements(arguments),
                biometrics: Self.makeBiometrics(arguments),
                // Le moteur de parole n'existe pas sur le simulateur : les tests d'interface en prennent un faux (décision D119).
                transcriber: Self.makeTranscriber(arguments),
                calendarEvents: Self.makeCalendar(arguments)
            ) { database, attachments, reminders in
                if resetData { return NoSync() }
                return CloudKitSyncService(
                    database: database,
                    attachments: attachments,
                    reminders: reminders,
                    notifier: SystemShareNotifier(activity: ShareActivityRepository(database: database), open: OpenItems.shared)
                )
            }
        }
        // Siri et Raccourcis écrivent dans les mêmes services, sans ouvrir l'app (décision D119).
        if case .success(let services) = services { IntentServices.current = services }
        // Une invitation de partage ouverte depuis un lien est acceptée par le service de synchronisation (décision D113).
        if case .success(let services) = services, let sync = services.sync as? CloudKitSyncService {
            InvitationCenter.shared.start { metadata in
                let accepted = await sync.accept(metadata)
                // Pour être prévenu des changements des autres, l'autorisation se demande à la première invitation acceptée (D16).
                if accepted { _ = await services.reminders.requestPermission() }
                return accepted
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

    /// Le Calendrier d'Apple. `-fake-calendar` en prend un faux, avec deux événements aujourd'hui et un accès à accorder en touchant le bouton,
    /// pour les tests d'interface : le simulateur n'a pas d'événements (décision D128).
    private static func makeCalendar(_ arguments: [String]) -> any CalendarEventsProviding {
        guard arguments.contains("-fake-calendar") else { return SystemCalendarEvents() }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        func at(_ hour: Int) -> Date { calendar.date(byAdding: .hour, value: hour, to: today) ?? today }
        return ManualCalendarEvents(
            access: .notDetermined,
            events: [
                CalendarEvent(id: "fake-allday", title: "Anniversaire de Léa", start: today, end: at(24), isAllDay: true),
                CalendarEvent(id: "fake-meeting", title: "Réunion d'équipe", start: at(10), end: at(11)),
            ]
        )
    }

    private static func makeTranscriber(_ arguments: [String]) -> any AudioTranscribing {
        if arguments.contains("-fake-transcriber") { return FakeAudioTranscriber() }
        return SystemAudioTranscriber()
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
                    .alert(
                        Text("Invitation impossible"),
                        isPresented: Binding(get: { invitations.message != nil }, set: { if !$0 { invitations.message = nil } })
                    ) {
                        Button("OK") {}
                    } message: {
                        Text(invitations.message ?? "")
                    }
            case .failure:
                DatabaseErrorView()
            }
        }
    }
}
