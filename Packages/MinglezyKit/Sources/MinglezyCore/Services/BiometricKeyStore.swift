import Foundation
import LocalAuthentication
import Security

/// Ce que l'appareil sait faire pour reconnaître la personne.
public enum BiometryKind: Sendable, Equatable {
    case none
    case faceID
    case touchID
    case opticID
}

/// Une clé de notes gardée pour la biométrie.
public struct StoredNoteKey: Sendable, Equatable, Codable {
    public var keyId: UUID
    public var key: Data

    public init(keyId: UUID, key: Data) {
        self.keyId = keyId
        self.key = key
    }
}

public enum BiometricFailure: Error, Equatable {
    /// La personne a annulé ou n'a pas été reconnue.
    case cancelled
    /// Plus de biométrie sur l'appareil, ou elle a changé : les clés gardées ne sont plus lisibles.
    case invalidated
    case unavailable
}

/// L'endroit où les clés des notes sont gardées pour être ouvertes par Face ID ou Touch ID (décision D99).
///
/// Une seule implémentation réelle, `KeychainBiometricKeyStore`. Les tests et les aperçus utilisent `ManualBiometrics`.
public protocol BiometricKeyStoring: Sendable {
    /// La biométrie que l'appareil peut utiliser maintenant. `.none` si elle manque ou n'est pas réglée.
    var kind: BiometryKind { get }
    /// Vrai quand la personne a choisi d'ouvrir ses notes avec la biométrie sur cet appareil.
    var isEnabled: Bool { get }
    /// Remplace les clés gardées et allume l'ouverture par biométrie.
    func save(_ keys: [StoredNoteKey]) throws
    /// Lit les clés après avoir reconnu la personne. `reason` s'affiche dans la fenêtre du système.
    func load(reason: String) async throws -> [StoredNoteKey]
    /// Efface les clés gardées et éteint l'ouverture par biométrie.
    func remove()
}

/// Pas de biométrie : valeur par défaut des aperçus et des tests.
public struct NoBiometrics: BiometricKeyStoring {
    public init() {}
    public var kind: BiometryKind { .none }
    public var isEnabled: Bool { false }
    public func save(_ keys: [StoredNoteKey]) throws { throw BiometricFailure.unavailable }
    public func load(reason: String) async throws -> [StoredNoteKey] { throw BiometricFailure.unavailable }
    public func remove() {}
}

/// Une biométrie simulée, en mémoire, pour les tests (décision D99). Elle reconnaît toujours la personne, sauf si `failure` est réglé.
public final class ManualBiometrics: BiometricKeyStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var keys: [StoredNoteKey]?
    private var currentKind: BiometryKind
    private var nextFailure: BiometricFailure?

    public init(kind: BiometryKind = .faceID) {
        currentKind = kind
    }

    public var kind: BiometryKind { locked { currentKind } }
    public var isEnabled: Bool { locked { keys != nil } }
    /// Les clés gardées, pour que les tests puissent regarder ce qui a été écrit.
    public var storedKeys: [StoredNoteKey]? { locked { keys } }

    /// La prochaine lecture échoue avec cette erreur, tant qu'elle est réglée.
    public var failure: BiometricFailure? {
        get { locked { nextFailure } }
        set { locked { nextFailure = newValue } }
    }

    public func save(_ keys: [StoredNoteKey]) throws {
        try locked {
            guard currentKind != .none else { throw BiometricFailure.unavailable }
            self.keys = keys
        }
    }

    public func load(reason: String) async throws -> [StoredNoteKey] {
        try locked {
            if let nextFailure { throw nextFailure }
            guard let keys else { throw BiometricFailure.invalidated }
            return keys
        }
    }

    public func remove() {
        locked { keys = nil }
    }

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }
}

/// Le Trousseau de l'iPhone, avec une règle d'accès qui exige Face ID ou Touch ID (décision D99).
///
/// - Les clés sont gardées dans **un seul élément** du Trousseau : une seule reconnaissance suffit pour toutes.
/// - L'élément n'est lisible que sur cet appareil, avec un code réglé (`WhenPasscodeSetThisDeviceOnly`), et il ne passe jamais par
///   le Trousseau iCloud.
/// - La règle est `biometryCurrentSet` : si les visages ou les empreintes enregistrés changent, l'élément devient illisible. Il faut
///   alors retaper le mot de passe, ce qui protège contre quelqu'un qui ajouterait son visage sur un iPhone déverrouillé.
// `UserDefaults` peut être lu et écrit depuis plusieurs fils, mais Swift ne le sait pas.
public final class KeychainBiometricKeyStore: BiometricKeyStoring, @unchecked Sendable {
    private static let service = "com.minglezy.notelock"
    private static let account = "keys"
    private static let flag = "noteLockBiometricsEnabled"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var kind: BiometryKind {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .none }
        switch context.biometryType {
        case .faceID: return .faceID
        case .touchID: return .touchID
        case .opticID: return .opticID
        default: return .none
        }
    }

    public var isEnabled: Bool {
        defaults.bool(forKey: Self.flag)
    }

    private var baseQuery: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: Self.service,
            kSecAttrAccount: Self.account,
            kSecAttrSynchronizable: false,
        ]
    }

    public func save(_ keys: [StoredNoteKey]) throws {
        var error: Unmanaged<CFError>?
        guard
            let access = SecAccessControlCreateWithFlags(
                nil,
                kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
                .biometryCurrentSet,
                &error
            )
        else { throw BiometricFailure.unavailable }

        SecItemDelete(baseQuery as CFDictionary)
        var query = baseQuery
        query[kSecValueData] = try JSONEncoder().encode(keys)
        query[kSecAttrAccessControl] = access
        guard SecItemAdd(query as CFDictionary, nil) == errSecSuccess else { throw BiometricFailure.unavailable }
        defaults.set(true, forKey: Self.flag)
    }

    public func load(reason: String) async throws -> [StoredNoteKey] {
        let query = baseQuery
        let status: (OSStatus, Data?) = await Task.detached(priority: .userInitiated) {
            // La lecture bloque jusqu'à ce que la personne soit reconnue ou ait annulé : jamais sur le fil principal.
            let context = LAContext()
            context.localizedReason = reason
            var read = query
            read[kSecReturnData] = true
            read[kSecMatchLimit] = kSecMatchLimitOne
            read[kSecUseAuthenticationContext] = context
            var result: CFTypeRef?
            let code = SecItemCopyMatching(read as CFDictionary, &result)
            return (code, result as? Data)
        }.value

        switch status.0 {
        case errSecSuccess:
            guard let data = status.1, let keys = try? JSONDecoder().decode([StoredNoteKey].self, from: data) else {
                remove()
                throw BiometricFailure.invalidated
            }
            return keys
        case errSecItemNotFound:
            // Les visages ou les empreintes ont changé, ou l'élément a disparu : on repart du mot de passe.
            remove()
            throw BiometricFailure.invalidated
        default:
            throw BiometricFailure.cancelled
        }
    }

    public func remove() {
        SecItemDelete(baseQuery as CFDictionary)
        defaults.set(false, forKey: Self.flag)
    }
}
