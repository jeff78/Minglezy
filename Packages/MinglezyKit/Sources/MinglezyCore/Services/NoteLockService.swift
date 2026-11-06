import CommonCrypto
import CryptoKit
import Foundation
import GRDB
import Synchronization

/// Le mot de passe des notes verrouillées et les clés qui en découlent (décisions D94 à D97).
///
/// Un mot de passe sert à ouvrir une **clé de notes**, tirée au hasard à la création. La base garde cette clé chiffrée par une clé
/// que le mot de passe produit (PBKDF2, sel aléatoire). Changer le mot de passe ne demande donc pas de rechiffrer les notes, et le
/// mot de passe n'est écrit nulle part.
///
/// Les clés chiffrées forment un trousseau (`NoteKeyRing`) qui voyage vers iCloud : tous les appareils ouvrent les mêmes notes avec le
/// même mot de passe. Il y a plusieurs clés quand deux appareils ont créé chacun la leur avant de se parler, ou après un mot de passe
/// réinitialisé. Aucune n'est supprimée, et un mot de passe ouvre toutes les clés qu'il peut ouvrir.
///
/// Les clés en clair n'existent qu'en mémoire, tant que les notes sont déverrouillées. `lock()` les oublie.
public final class NoteLockService: Sendable {
    public static let minimumPasswordLength = 8
    public static let defaultIterations = 600_000

    public enum Failure: Error, Equatable {
        case tooShort
        case alreadyExists
        case noPassword
        case wrongPassword
    }

    private struct OpenKey: Sendable {
        let keyId: UUID
        let createdAt: Int64
        let key: SymmetricKey
    }

    /// Une clé de notes que le mot de passe vient d'ouvrir, avec sa version chiffrée.
    private struct Opened: Sendable {
        let wrapped: WrappedNoteKey
        let key: SymmetricKey
    }

    private let database: AppDatabase
    private let iterations: Int
    private let session = Mutex<[OpenKey]>([])

    /// - Parameter iterations: le nombre de tours de PBKDF2 d'un nouveau mot de passe. Un mot de passe déjà créé garde le sien.
    public init(database: AppDatabase, iterations: Int = NoteLockService.defaultIterations) {
        self.database = database
        self.iterations = iterations
    }

    /// Vrai quand au moins un mot de passe existe sur cet appareil, créé ici ou reçu d'iCloud.
    public func hasPassword() async throws -> Bool {
        try await !loadRing().isEmpty
    }

    /// La clé qui verrouille une nouvelle note : la plus récente des clés déverrouillées.
    public var key: SymmetricKey? {
        session.withLock { $0.max { $0.createdAt < $1.createdAt }?.key }
    }

    /// La clé qui ouvre cette note, parmi celles qui sont déverrouillées. `nil` si aucune ne l'ouvre.
    public func key(opening note: Note) -> SymmetricKey? {
        session.withLock { keys in keys.first { (try? NoteCipher.open(note.blocks, with: $0.key)) != nil }?.key }
    }

    public var isUnlocked: Bool {
        !session.withLock { $0.isEmpty }
    }

    // MARK: - Créer, ouvrir

    /// Crée le premier mot de passe et déverrouille les notes. Un mot de passe existant n'est jamais remplacé ici.
    public func createPassword(_ password: String) async throws {
        let password = Self.normalized(password)
        guard password.count >= Self.minimumPasswordLength else { throw Failure.tooShort }
        guard try await loadRing().isEmpty else { throw Failure.alreadyExists }
        try await addNewKey(password, keepsOpen: true)
    }

    /// Déverrouille les notes. Tous les mots de passe qui existent sont essayés. Lève `wrongPassword` si aucun n'ouvre une clé.
    public func unlock(password: String) async throws {
        let password = Self.normalized(password)
        let ring = try await loadRing()
        guard !ring.isEmpty else { throw Failure.noPassword }
        let opened = try await open(ring.keys, with: password)
        guard !opened.isEmpty else { throw Failure.wrongPassword }
        remember(opened)
    }

    /// Oublie les clés : les notes sont de nouveau verrouillées.
    public func lock() {
        session.withLock { $0 = [] }
    }

    // MARK: - Changer, réinitialiser

    /// Change le mot de passe de toutes les clés que `current` ouvre. Les notes ne sont pas touchées : leurs clés restent les mêmes.
    public func changePassword(current: String, to new: String) async throws {
        let current = Self.normalized(current)
        let new = Self.normalized(new)
        guard new.count >= Self.minimumPasswordLength else { throw Failure.tooShort }
        let ring = try await loadRing()
        guard !ring.isEmpty else { throw Failure.noPassword }
        let opened = try await open(ring.keys, with: current)
        guard !opened.isEmpty else { throw Failure.wrongPassword }

        let iterations = iterations
        let rewrapped = try await Task.detached(priority: .userInitiated) { () throws -> [WrappedNoteKey] in
            try opened.map { entry in
                let salt = Self.randomSalt()
                let wrapper = try Self.derive(new, salt: salt, iterations: iterations)
                var updated = entry.wrapped
                updated.salt = salt
                updated.iterations = iterations
                updated.wrapped = try Self.wrap(entry.key, with: wrapper)
                updated.updatedAt = Date.now.databaseMilliseconds
                return updated
            }
        }.value
        // Changer le mot de passe ne déverrouille pas les notes : les clés ouvertes pour le changement sont oubliées.
        try await store(NoteKeyRing(keys: rewrapped))
    }

    /// Mot de passe oublié : une nouvelle clé, avec un nouveau mot de passe, pour les notes verrouillées à partir de maintenant.
    /// Les notes restent verrouillées : il faut saisir le nouveau mot de passe pour les ouvrir.
    /// Les anciennes clés restent : les anciennes notes s'ouvrent toujours avec l'ancien mot de passe, si on le retrouve.
    public func resetPassword(to new: String) async throws {
        let new = Self.normalized(new)
        guard new.count >= Self.minimumPasswordLength else { throw Failure.tooShort }
        try await addNewKey(new, keepsOpen: false)
    }

    // MARK: - Trousseau

    private func addNewKey(_ password: String, keepsOpen: Bool) async throws {
        let iterations = iterations
        let created = try await Task.detached(priority: .userInitiated) { () throws -> Opened in
            let noteKey = SymmetricKey(size: .bits256)
            let salt = Self.randomSalt()
            let wrapper = try Self.derive(password, salt: salt, iterations: iterations)
            let now = Date.now.databaseMilliseconds
            let entry = WrappedNoteKey(
                keyId: UUID(),
                salt: salt,
                iterations: iterations,
                wrapped: try Self.wrap(noteKey, with: wrapper),
                createdAt: now,
                updatedAt: now
            )
            return Opened(wrapped: entry, key: noteKey)
        }.value
        try await store(NoteKeyRing(keys: [created.wrapped]))
        if keepsOpen { remember([created]) }
    }

    private func loadRing() async throws -> NoteKeyRing {
        try await database.reader.read { db in
            NoteKeyRing(
                text: try String.fetchOne(db, sql: "SELECT keys FROM noteLock WHERE id = ?", arguments: [NoteLockRecord.singletonId])
            )
        }
    }

    /// Ajoute ces clés au trousseau gardé, qui est relu dans la même écriture : une fusion venue d'iCloud pendant ce temps n'est
    /// jamais écrasée.
    private func store(_ ring: NoteKeyRing) async throws {
        try await database.writer.write { db in
            let stored = try NoteLockRecord.fetchOne(db, key: NoteLockRecord.singletonId)
            let merged = NoteKeyRing.merged(NoteKeyRing(text: stored?.keys), ring)
            guard merged.text != stored?.keys else { return }
            var record = stored ?? NoteLockRecord(ring: merged)
            record.keys = merged.text
            record.updatedAt = .now
            try record.save(db)
        }
    }

    private func open(_ keys: [WrappedNoteKey], with password: String) async throws -> [Opened] {
        try await Task.detached(priority: .userInitiated) {
            keys.compactMap { entry in
                guard let wrapper = try? Self.derive(password, salt: entry.salt, iterations: entry.iterations),
                    let noteKey = try? Self.unwrap(entry.wrapped, with: wrapper)
                else { return nil }
                return Opened(wrapped: entry, key: noteKey)
            }
        }.value
    }

    private func remember(_ opened: [Opened]) {
        session.withLock { keys in
            for entry in opened where !keys.contains(where: { $0.keyId == entry.wrapped.keyId }) {
                keys.append(OpenKey(keyId: entry.wrapped.keyId, createdAt: entry.wrapped.createdAt, key: entry.key))
            }
        }
    }

    // MARK: - Chiffrement des clés

    private static let wrapContext = Data("minglezy.lockkey.v1".utf8)

    private static func randomSalt() -> Data {
        Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
    }

    private static func wrap(_ noteKey: SymmetricKey, with wrapper: SymmetricKey) throws -> Data {
        let box = try AES.GCM.seal(noteKey.withUnsafeBytes { Data($0) }, using: wrapper, authenticating: wrapContext)
        guard let combined = box.combined else { throw Failure.noPassword }
        return combined
    }

    private static func unwrap(_ wrapped: Data, with wrapper: SymmetricKey) throws -> SymmetricKey {
        let box = try AES.GCM.SealedBox(combined: wrapped)
        return SymmetricKey(data: try AES.GCM.open(box, using: wrapper, authenticating: wrapContext))
    }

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
