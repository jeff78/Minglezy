import Foundation

/// Les services de l'app, créés une fois au lancement et transmis aux écrans.
public final class AppServices: Sendable {
    public let database: AppDatabase
    public let attachments: AttachmentStore
    public let reminders: any ReminderScheduling
    public let notes: NoteRepository
    public let tasks: TaskRepository
    public let spaces: SpaceRepository
    public let smartFolders: SmartFolderRepository
    public let smartTaskLists: SmartTaskListRepository
    public let trash: TrashRepository
    public let search: SearchRepository
    public let attachmentText: AttachmentTextIndexer
    public let suggestions: SuggestionService
    public let export: ExportService
    public let noteLock: NoteLockService
    public let sync: any SyncControlling
    public let sharing: any SharingControlling
    public let shares: ShareRepository
    public let activity: ShareActivityRepository
    /// Les notes ouvertes à l'écran, pour ne pas prévenir de ce qu'on est en train de lire.
    public let openItems = OpenItems.shared
    public let entitlements: any EntitlementProviding
    /// Transcrit un son en texte, sur l'appareil (décision D119).
    public let transcriber: any AudioTranscribing
    /// Les événements du Calendrier d'Apple, montrés dans l'agenda des tâches (décision D128).
    public let calendarEvents: any CalendarEventsProviding

    public init(
        database: AppDatabase,
        attachments: AttachmentStore,
        reminders: any ReminderScheduling = NoReminderScheduler(),
        sync: any SyncControlling = NoSync(),
        entitlements: any EntitlementProviding = NoEntitlements(),
        lockIterations: Int = NoteLockService.defaultIterations,
        biometrics: any BiometricKeyStoring = NoBiometrics(),
        transcriber: any AudioTranscribing = SystemAudioTranscriber(),
        calendarEvents: any CalendarEventsProviding = NoCalendarEvents(),
        exportsDirectory: URL? = nil
    ) {
        self.database = database
        self.transcriber = transcriber
        self.calendarEvents = calendarEvents
        self.attachments = attachments
        self.reminders = reminders
        self.sync = sync
        // La synchronisation iCloud sait aussi partager : un seul objet pour les deux (décision D113).
        self.sharing = (sync as? any SharingControlling) ?? NoSharing()
        self.shares = ShareRepository(database: database)
        self.activity = ShareActivityRepository(database: database)
        self.entitlements = entitlements
        let notes = NoteRepository(database: database, attachments: attachments)
        let tasks = TaskRepository(database: database, reminders: reminders)
        self.notes = notes
        self.tasks = tasks
        self.spaces = SpaceRepository(database: database)
        self.smartFolders = SmartFolderRepository(database: database)
        self.smartTaskLists = SmartTaskListRepository(database: database)
        self.search = SearchRepository(database: database)
        self.attachmentText = AttachmentTextIndexer(database: database, attachments: attachments)
        self.suggestions = SuggestionService(database: database, notes: notes, tasks: tasks)
        // Le dossier temporaire commun dans l'app. Les services de test ont chacun le leur : un reverrouillage dans un test vide
        // le dossier commun (`AttachmentStore.forgetOpenedFiles`), et effaçait l'export d'un autre test qui tournait en même temps (D180).
        self.export =
            exportsDirectory.map { ExportService(database: database, attachments: attachments, archivesDirectory: $0) }
            ?? ExportService(database: database, attachments: attachments)
        self.noteLock = NoteLockService(database: database, iterations: lockIterations, biometrics: biometrics, attachments: attachments)
        self.trash = TrashRepository(database: database, attachments: attachments, reminders: reminders)
    }

    /// Services réels, stockés dans Application Support.
    /// `resetData` efface d'abord toutes les données, pour les tests d'interface.
    /// `makeSync` fabrique la synchronisation à partir de la base, des images et des rappels.
    public static func live(
        resetData: Bool = false,
        entitlements: any EntitlementProviding = NoEntitlements(),
        biometrics: any BiometricKeyStoring = NoBiometrics(),
        transcriber: any AudioTranscribing = SystemAudioTranscriber(),
        calendarEvents: any CalendarEventsProviding = SystemCalendarEvents(),
        makeSync: (AppDatabase, AttachmentStore, any ReminderScheduling) -> any SyncControlling = { _, _, _ in NoSync() }
    ) throws -> AppServices {
        let fileManager = FileManager.default
        let support = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let attachmentsDirectory = support.appending(path: "Attachments", directoryHint: .isDirectory)

        if resetData {
            try? fileManager.removeItem(at: support.appending(path: "Database", directoryHint: .isDirectory))
            try? fileManager.removeItem(at: attachmentsDirectory)
        }

        let database = try AppDatabase.openShared()
        // Les copies lisibles des fichiers chiffrés ne survivent jamais à un lancement (D129).
        AttachmentStore.removeLeftoverOpenedFiles()
        let attachments = AttachmentStore(directory: attachmentsDirectory)
        let reminders = SystemReminderScheduler()
        return AppServices(
            database: database,
            attachments: attachments,
            reminders: reminders,
            sync: makeSync(database, attachments, reminders),
            entitlements: entitlements,
            biometrics: biometrics,
            transcriber: transcriber,
            calendarEvents: calendarEvents
        )
    }

    /// Services jetables, en mémoire, pour les tests et les aperçus.
    public static func inMemory(
        reminders: any ReminderScheduling = NoReminderScheduler(),
        sync: any SyncControlling = NoSync(),
        entitlements: any EntitlementProviding = NoEntitlements(),
        lockIterations: Int = 1_000,
        biometrics: any BiometricKeyStoring = NoBiometrics(),
        transcriber: any AudioTranscribing = FakeAudioTranscriber(),
        calendarEvents: any CalendarEventsProviding = NoCalendarEvents()
    ) throws -> AppServices {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let exports = FileManager.default.temporaryDirectory.appending(path: "Exports-\(UUID().uuidString)", directoryHint: .isDirectory)
        return AppServices(
            database: try AppDatabase.inMemory(),
            attachments: AttachmentStore(directory: directory),
            reminders: reminders,
            sync: sync,
            entitlements: entitlements,
            lockIterations: lockIterations,
            biometrics: biometrics,
            transcriber: transcriber,
            calendarEvents: calendarEvents,
            exportsDirectory: exports
        )
    }
}
