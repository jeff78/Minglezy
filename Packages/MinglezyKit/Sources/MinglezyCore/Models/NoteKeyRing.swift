import Foundation
import GRDB

/// Une clé de notes, chiffrée par un mot de passe (décision D97).
public struct WrappedNoteKey: Codable, Sendable, Equatable, Hashable {
    /// Identifie la clé elle-même. Changer le mot de passe la rechiffre sans changer son identifiant.
    public var keyId: UUID
    public var salt: Data
    public var iterations: Int
    /// La clé des notes, chiffrée par une clé que le mot de passe produit.
    public var wrapped: Data
    /// Quand la clé a été créée, en millisecondes. La plus récente sert à verrouiller les nouvelles notes.
    public var createdAt: Int64
    /// Quand le mot de passe de cette clé a changé pour la dernière fois, en millisecondes.
    public var updatedAt: Int64

    public init(keyId: UUID, salt: Data, iterations: Int, wrapped: Data, createdAt: Int64, updatedAt: Int64) {
        self.keyId = keyId
        self.salt = salt
        self.iterations = iterations
        self.wrapped = wrapped
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

/// Toutes les clés de notes de l'utilisateur, avec le mot de passe qui ouvre chacune.
///
/// Il y en a une en général. Il y en a plusieurs quand deux appareils ont créé chacun leur mot de passe avant de se parler, ou
/// après un mot de passe oublié et recréé : l'ancienne clé reste, et l'ancien mot de passe ouvre toujours les anciennes notes.
/// Une clé n'est donc jamais supprimée, et deux trousseaux se fusionnent en gardant toutes les clés, sans rien perdre.
public struct NoteKeyRing: Codable, Sendable, Equatable {
    public var keys: [WrappedNoteKey]

    public init(keys: [WrappedNoteKey] = []) {
        self.keys = keys
    }

    public var isEmpty: Bool { keys.isEmpty }

    // MARK: - Texte

    /// Le texte qui voyage et qui est gardé. Toujours le même pour un même trousseau (clés triées), pour que deux appareils
    /// qui ont fusionné la même chose gardent le même texte.
    public var text: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let sorted = NoteKeyRing(keys: keys.sorted { $0.keyId.uuidString < $1.keyId.uuidString })
        guard let data = try? encoder.encode(sorted), let text = String(data: data, encoding: .utf8) else { return #"{"keys":[]}"# }
        return text
    }

    /// Un texte illisible, par exemple venu d'une version plus récente, donne un trousseau vide.
    public init(text: String?) {
        guard let data = text?.data(using: .utf8), let ring = try? JSONDecoder().decode(NoteKeyRing.self, from: data) else {
            self.init()
            return
        }
        self = ring
    }

    // MARK: - Fusion

    /// Réunit deux trousseaux. Pour une même clé, la version dont le mot de passe a changé en dernier gagne. À égalité, on
    /// départage sur la valeur, pour que tous les appareils choisissent la même sans se concerter.
    public static func merged(_ first: NoteKeyRing, _ second: NoteKeyRing) -> NoteKeyRing {
        var byId: [UUID: WrappedNoteKey] = [:]
        for key in first.keys + second.keys {
            guard let known = byId[key.keyId] else {
                byId[key.keyId] = key
                continue
            }
            if key.updatedAt != known.updatedAt {
                if key.updatedAt > known.updatedAt { byId[key.keyId] = key }
            } else if key.wrapped.base64EncodedString() > known.wrapped.base64EncodedString() {
                byId[key.keyId] = key
            }
        }
        return NoteKeyRing(keys: Array(byId.values))
    }
}

/// La ligne qui porte le trousseau, synchronisée comme le reste (décision D97). Il n'y en a qu'une, de numéro fixe.
public struct NoteLockRecord: Codable, Sendable, Equatable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    /// Le texte du trousseau (`NoteKeyRing.text`).
    public var keys: String

    /// Le numéro de la seule ligne. Le même sur tous les appareils : deux appareils qui créent un mot de passe écrivent le même
    /// enregistrement, et leurs trousseaux se fusionnent.
    public static let singletonId = UUID(uuidString: "6E6F7465-4C4F-434B-8000-000000000001")!

    public init(ring: NoteKeyRing, now: Date = .now) {
        self.id = Self.singletonId
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.keys = ring.text
    }
}

extension NoteLockRecord: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "noteLock"
}
