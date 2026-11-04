import Foundation

/// Les services de l'app, créés une fois au lancement et transmis aux écrans.
public final class AppServices: Sendable {
    public let database: AppDatabase
    public let attachments: AttachmentStore
    public let reminders: any ReminderScheduling
    public let notes: NoteRepository
    public let tasks: TaskRepository
    public let spaces: SpaceRepository
    public let trash: TrashRepository
    public let search: SearchRepository

    public init(
        database: AppDatabase,
        attachments: AttachmentStore,
        reminders: any ReminderScheduling = NoReminderScheduler()
    ) {
        self.database = database
        self.attachments = attachments
        self.reminders = reminders
        self.notes = NoteRepository(database: database, attachments: attachments)
        self.tasks = TaskRepository(database: database, reminders: reminders)
        self.spaces = SpaceRepository(database: database)
        self.search = SearchRepository(database: database)
        self.trash = TrashRepository(database: database, attachments: attachments, reminders: reminders)
    }

    /// Services réels, stockés dans Application Support.
    /// `resetData` efface d'abord toutes les données, pour les tests d'interface.
    public static func live(resetData: Bool = false) throws -> AppServices {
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

        return AppServices(
            database: try AppDatabase.openShared(),
            attachments: AttachmentStore(directory: attachmentsDirectory),
            reminders: SystemReminderScheduler()
        )
    }

    /// Services jetables, en mémoire, pour les tests et les aperçus.
    public static func inMemory(reminders: any ReminderScheduling = NoReminderScheduler()) throws -> AppServices {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        return AppServices(
            database: try AppDatabase.inMemory(),
            attachments: AttachmentStore(directory: directory),
            reminders: reminders
        )
    }
}
