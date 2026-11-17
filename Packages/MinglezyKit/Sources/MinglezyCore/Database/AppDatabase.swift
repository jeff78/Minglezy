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

        return try open(at: folder.appending(path: "minglezy.sqlite"))
    }

    /// Ouvre la base de ce fichier, applique les migrations manquantes et vide son journal.
    static func open(at url: URL) throws -> AppDatabase {
        let pool = try DatabasePool(path: url.path(percentEncoded: false), configuration: makeConfiguration())
        let database = try AppDatabase(pool)
        // Ce qu'une session précédente a laissé dans le journal, si iOS a arrêté l'app avant qu'il soit vidé, n'y reste pas (D180).
        _ = try? pool.writeWithoutTransaction { db in try db.checkpoint(.truncate) }
        return database
    }

    /// Recopie le journal dans le fichier de la base, puis le vide (D180).
    ///
    /// La base tient un journal (`minglezy.sqlite-wal`) : ce qu'on vient d'effacer ou de chiffrer y reste lisible, et l'ancienne page
    /// reste dans le fichier de la base, jusqu'au prochain point de contrôle. `secure_delete` ne touche pas au journal. À appeler
    /// après un verrouillage, un changement de mot de passe et un effacement définitif, sinon le texte part dans les sauvegardes.
    /// Une lecture en cours peut empêcher de vider le journal : on réessaie un peu plus tard, puis on abandonne sans erreur.
    public func eraseJournal() async {
        for attempt in 1...5 {
            do {
                try await writer.writeWithoutTransaction { db in _ = try db.checkpoint(.truncate) }
                return
            } catch {
                guard attempt < 5 else { return }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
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
