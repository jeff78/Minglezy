import Foundation

/// Les services de l'app, créés une fois au lancement et transmis aux écrans.
public final class AppServices: Sendable {
    public let database: AppDatabase
    public let attachments: AttachmentStore
    public let notes: NoteRepository

    public init(database: AppDatabase, attachments: AttachmentStore) {
        self.database = database
        self.attachments = attachments
        self.notes = NoteRepository(database: database, attachments: attachments)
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
            attachments: AttachmentStore(directory: attachmentsDirectory)
        )
    }

    /// Services jetables, en mémoire, pour les tests et les aperçus.
    public static func inMemory() throws -> AppServices {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        return AppServices(database: try AppDatabase.inMemory(), attachments: AttachmentStore(directory: directory))
    }
}
