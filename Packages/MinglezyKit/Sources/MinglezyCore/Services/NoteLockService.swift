import CommonCrypto
import CryptoKit
import Foundation
import GRDB
import Synchronization

/// Le mot de passe des notes verrouillées et la clé qui en découle (décisions D94 à D96).
///
/// Un seul mot de passe pour toutes les notes. Il ne sert qu'à ouvrir la **clé des notes**, tirée au hasard à la création.
/// La base garde cette clé chiffrée par une clé que le mot de passe produit (PBKDF2, sel aléatoire). Changer le mot de passe
/// ne demandera donc pas de rechiffrer les notes, et le mot de passe n'est écrit nulle part.
///
/// La clé en clair n'existe qu'en mémoire, tant que les notes sont déverrouillées. `lock()` l'oublie.
public final class NoteLockService: Sendable {
    public static let minimumPasswordLength = 8
    public static let defaultIterations = 600_000

    public enum Failure: Error, Equatable {
        case tooShort
        case alreadyExists
        case noPassword
        case wrongPassword
    }

    private let database: AppDatabase
    private let iterations: Int
    private let session = Mutex<SymmetricKey?>(nil)

    /// - Parameter iterations: le nombre de tours de PBKDF2 d'un nouveau mot de passe. Un mot de passe déjà créé garde le sien.
    public init(database: AppDatabase, iterations: Int = NoteLockService.defaultIterations) {
        self.database = database
        self.iterations = iterations
    }

    /// Vrai quand le mot de passe a déjà été créé sur cet appareil.
    public func hasPassword() async throws -> Bool {
        try await database.reader.read { try Row.fetchOne($0, sql: "SELECT 1 FROM noteLock WHERE id = 1") != nil }
    }

    /// La clé des notes, tant qu'elles sont déverrouillées.
    public var key: SymmetricKey? {
        session.withLock { $0 }
    }

    public var isUnlocked: Bool {
        key != nil
    }

    /// Crée le mot de passe et déverrouille les notes. Un mot de passe existant n'est jamais remplacé ici.
    public func createPassword(_ password: String) async throws {
        let password = Self.normalized(password)
        guard password.count >= Self.minimumPasswordLength else { throw Failure.tooShort }
        guard try await !hasPassword() else { throw Failure.alreadyExists }

        let iterations = iterations
        let record = try await Task.detached(priority: .userInitiated) {
            let master = SymmetricKey(size: .bits256)
            let salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
            let wrapper = try Self.derive(password, salt: salt, iterations: iterations)
            let wrapped = try AES.GCM.seal(
                master.withUnsafeBytes { Data($0) },
                using: wrapper,
                authenticating: Self.wrapContext
            )
            guard let combined = wrapped.combined else { throw Failure.noPassword }
            return Record(salt: salt, iterations: iterations, wrappedKey: combined, master: master)
        }.value

        try await database.writer.write { db in
            try db.execute(
                sql: "INSERT INTO noteLock (id, salt, iterations, wrappedKey, createdAt) VALUES (1, ?, ?, ?, ?)",
                arguments: [record.salt, record.iterations, record.wrappedKey, Date.now]
            )
        }
        session.withLock { $0 = record.master }
    }

    /// Déverrouille les notes. Lève `wrongPassword` si le mot de passe n'ouvre pas la clé.
    public func unlock(password: String) async throws {
        let password = Self.normalized(password)
        let stored = try await database.reader.read { db in
            try Row.fetchOne(db, sql: "SELECT salt, iterations, wrappedKey FROM noteLock WHERE id = 1")
                .map { (salt: $0["salt"] as Data, iterations: $0["iterations"] as Int, wrapped: $0["wrappedKey"] as Data) }
        }
        guard let stored else { throw Failure.noPassword }

        let master = try await Task.detached(priority: .userInitiated) { () throws -> SymmetricKey in
            let wrapper = try Self.derive(password, salt: stored.salt, iterations: stored.iterations)
            guard let box = try? AES.GCM.SealedBox(combined: stored.wrapped),
                let clear = try? AES.GCM.open(box, using: wrapper, authenticating: Self.wrapContext)
            else { throw Failure.wrongPassword }
            return SymmetricKey(data: clear)
        }.value
        session.withLock { $0 = master }
    }

    /// Oublie la clé : les notes sont de nouveau verrouillées.
    public func lock() {
        session.withLock { $0 = nil }
    }

    // MARK: - Clés

    private struct Record: Sendable {
        let salt: Data
        let iterations: Int
        let wrappedKey: Data
        let master: SymmetricKey
    }

    private static let wrapContext = Data("minglezy.lockkey.v1".utf8)

    /// Deux saisies équivalentes pour Unicode (un « é » d'un seul signe ou de deux) donnent la même clé.
    static func normalized(_ password: String) -> String {
        password.precomposedStringWithCanonicalMapping
    }

    static func derive(_ password: String, salt: Data, iterations: Int) throws -> SymmetricKey {
        var derived = [UInt8](repeating: 0, count: 32)
        let status = derived.withUnsafeMutableBufferPointer { output in
            salt.withUnsafeBytes { saltBytes in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    password,
                    password.utf8.count,
                    saltBytes.bindMemory(to: UInt8.self).baseAddress,
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    output.baseAddress,
                    output.count
                )
            }
        }
        guard status == kCCSuccess else { throw Failure.wrongPassword }
        return SymmetricKey(data: derived)
    }
}
