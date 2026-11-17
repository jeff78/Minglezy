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

/// Les services de l'app, et leur nouvel essai quand la base n'a pas pu s'ouvrir.
///
/// iOS peut lancer l'app avant le premier déverrouillage qui suit un redémarrage (préchauffage, notification silencieuse
/// d'iCloud). La base, protégée jusqu'à ce déverrouillage, est alors illisible. Le même processus sert ensuite quand
/// l'utilisateur ouvre l'app : sans nouvel essai, il resterait sur l'écran d'erreur jusqu'à ce qu'on le ferme (D147).
@MainActor @Observable
final class Launch {
    private(set) var services: Result<AppServices, any Error>
    @ObservationIgnored private var protectedDataWatch: Task<Void, Never>?

    init() {
        services = Self.open()
        connect()
        watchProtectedData()
    }

    /// Rouvre la base si elle n'a pas pu s'ouvrir. Sans effet quand tout va bien.
    func retry() {
        guard case .failure = services else { return }
        services = Self.open()
        connect()
    }

    /// Lancée en arrière-plan avant le premier déverrouillage, l'app n'affiche aucune fenêtre : `DatabaseErrorView` n'existe pas
    /// pour attendre la base. C'est donc ici qu'on attend que l'iPhone la rende lisible, sans quoi Siri répondait « Minglezy n'est
    /// pas prête » jusqu'à ce qu'on ouvre l'app (D180).
    private func watchProtectedData() {
        guard case .failure = services, protectedDataWatch == nil else { return }
        protectedDataWatch = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.protectedDataDidBecomeAvailableNotification) {
                guard let self else { return }
                self.retry()
                if case .success = self.services { return }
            }
        }
    }

    private static func open() -> Result<AppServices, any Error> {
        // Les tests d'interface repartent d'une base vide, et ne touchent pas à iCloud. Jamais dans l'app publiée.
        let arguments = TestLaunch.arguments
        let resetData = arguments.contains("-reset-data")
        return Result {
            try AppServices.live(
                resetData: resetData,
                entitlements: MinglezyApp.makeEntitlements(arguments),
                biometrics: MinglezyApp.makeBiometrics(arguments),
                // Le moteur de parole n'existe pas sur le simulateur : les tests d'interface en prennent un faux (décision D119).
                transcriber: MinglezyApp.makeTranscriber(arguments),
                calendarEvents: MinglezyApp.makeCalendar(arguments)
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
    }

    private func connect() {
        guard case .success(let services) = services else { return }
        // Siri et Raccourcis écrivent dans les mêmes services, sans ouvrir l'app (décision D119).
        IntentServices.current = services
        // Une invitation de partage ouverte depuis un lien est acceptée par le service de synchronisation (décision D113).
        if Collaboration.isEnabled, let sync = services.sync as? CloudKitSyncService {
            InvitationCenter.shared.start { metadata in
                let accepted = await sync.accept(metadata)
                // Pour être prévenu des changements des autres, l'autorisation se demande à la première invitation acceptée (D16).
                if accepted { _ = await services.reminders.requestPermission() }
                return accepted
            }
        }
    }
}

@main
struct MinglezyApp: App {
    /// Les services sont créés au lancement, et recréés si la base n'a pas pu s'ouvrir (`Launch`).
    /// En cas d'échec, l'app ne bascule jamais vers une base vide en silence.
    @State private var launch: Launch
    private let notificationDelegate = NotificationDelegate()
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var invitations = InvitationCenter.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UNUserNotificationCenter.current().delegate = notificationDelegate
        let arguments = TestLaunch.arguments
        // La collaboration est sortie de la V1 (D151) : seuls les tests d'interface la rouvrent, avant que les services existent.
        #if DEBUG
            if arguments.contains("-enable-collaboration") { Collaboration.isEnabled = true }
            // Les vidéos de la fiche App Store montrent chaque appui de doigt (D166).
            TouchIndicator.installIfRequested()
        #endif
        // L'affichage des tâches et des notes est retenu d'un lancement à l'autre : les tests repartent toujours du même (D108).
        if arguments.contains("-reset-data") { DisplayDefaults.resetForTests(factory: arguments.contains("-factory-settings")) }
        _launch = State(initialValue: Launch())
    }

    /// Minglezy Plus vient de l'App Store. `-fake-plus` et `-fake-plus-off` fixent l'état pour les tests d'interface,
    /// qui ne doivent pas dépendre de ce que le simulateur garde des achats de test.
    static func makeEntitlements(_ arguments: [String]) -> any EntitlementProviding {
        if arguments.contains("-fake-plus") { return ManualEntitlements(active: true) }
        if arguments.contains("-fake-plus-off") { return ManualEntitlements(active: false) }
        return EntitlementService()
    }

    /// Le Calendrier d'Apple. `-fake-calendar` en prend un faux, avec deux événements aujourd'hui et un accès à accorder en touchant le bouton,
    /// pour les tests d'interface : le simulateur n'a pas d'événements (décision D128).
    static func makeCalendar(_ arguments: [String]) -> any CalendarEventsProviding {
        guard arguments.contains("-fake-calendar") else { return SystemCalendarEvents() }
        let calendar = Calendar.current
        // `-demo-english` : les événements en anglais, pour les captures de la fiche App Store en anglais.
        let english = arguments.contains("-demo-english")
        let today = calendar.startOfDay(for: .now)
        func at(_ hour: Int) -> Date { calendar.date(byAdding: .hour, value: hour, to: today) ?? today }
        return ManualCalendarEvents(
            access: .notDetermined,
            events: [
                CalendarEvent(id: "fake-allday", title: english ? "Lea's birthday" : "Anniversaire de Léa", start: today, end: at(24), isAllDay: true),
                CalendarEvent(id: "fake-meeting", title: english ? "Team meeting" : "Réunion d'équipe", start: at(10), end: at(11)),
            ]
        )
    }

    static func makeTranscriber(_ arguments: [String]) -> any AudioTranscribing {
        if arguments.contains("-fake-transcriber") {
            // En anglais (`-demo-english`), un texte qui ressemble à une vraie note vocale, pour les captures de la fiche.
            if arguments.contains("-demo-english") {
                return FakeAudioTranscriber(result: .success("Pick up the train tickets, then call Anna about Friday dinner."))
            }
            return FakeAudioTranscriber()
        }
        return SystemAudioTranscriber()
    }

    /// Face ID et Touch ID viennent du Trousseau de l'iPhone. `-fake-biometrics` les remplace par une reconnaissance simulée qui réussit
    /// toujours, pour les tests d'interface : le simulateur n'a pas de visage ou d'empreinte enregistrés.
    static func makeBiometrics(_ arguments: [String]) -> any BiometricKeyStoring {
        if arguments.contains("-fake-biometrics") { return ManualBiometrics() }
        return KeychainBiometricKeyStore()
    }

    var body: some Scene {
        WindowGroup {
            switch launch.services {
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
                    .onReceive(NotificationCenter.default.publisher(for: UIApplication.protectedDataDidBecomeAvailableNotification)) { _ in
                        launch.retry()
                    }
                    .onChange(of: scenePhase) { _, phase in
                        if phase == .active { launch.retry() }
                    }
            }
        }
    }
}
