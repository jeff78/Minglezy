import Foundation
import GRDB

/// Point d'accès unique à la base locale.
///
/// L'app lit et écrit uniquement ici ; la synchronisation iCloud viendra
/// s'y brancher en arrière-plan (jalon 5).
public final class AppDatabase: Sendable {
    /// Connexion en écriture. Les lectures passent par `reader`.
    public let writer: any DatabaseWriter

    public var reader: any DatabaseReader { writer }

    /// Ouvre la base fournie et applique les migrations manquantes.
    public init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }
}

// MARK: - Ouverture

extension AppDatabase {
    /// Base de l'app, stockée dans Application Support.
    ///
    /// Le dossier est protégé avec `completeUntilFirstUserAuthentication`
    /// pour que la synchronisation puisse tourner en arrière-plan.
    public static func openShared(fileManager: FileManager = .default) throws -> AppDatabase {
        let folder =
            try fileManager
            .url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appending(path: "Database", directoryHint: .isDirectory)

        var attributes: [FileAttributeKey: Any] = [:]
        #if os(iOS)
            attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: attributes)
        if !attributes.isEmpty {
            try fileManager.setAttributes(attributes, ofItemAtPath: folder.path(percentEncoded: false))
        }

        let url = folder.appending(path: "minglezy.sqlite")
        let pool = try DatabasePool(path: url.path(percentEncoded: false), configuration: makeConfiguration())
        return try AppDatabase(pool)
    }

    /// Base vide en mémoire, pour les tests et les aperçus SwiftUI.
    public static func inMemory() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue(configuration: makeConfiguration()))
    }

    static func makeConfiguration() -> Configuration {
        var configuration = Configuration()
        configuration.label = "Minglezy"
        configuration.prepareDatabase { db in
            // Ce qui est effacé est écrasé de zéros, au lieu de rester lisible dans les pages libérées du fichier : le texte d'une
            // note qu'on verrouille, ou celui lu dans ses images, ne doit pas survivre à son effacement (D129).
            try db.execute(sql: "PRAGMA secure_delete = ON")
            // Le découpeur de l'index de recherche, connu de chaque connexion (D147).
            db.add(tokenizer: SearchTokenizer.self)
        }
        return configuration
    }
}

extension Date {
    /// La date telle que la base la garde, à la milliseconde (décision D8) : deux dates égales en base le sont ici aussi.
    public var databaseMilliseconds: Int64 {
        Int64((timeIntervalSince1970 * 1000).rounded())
    }
}
