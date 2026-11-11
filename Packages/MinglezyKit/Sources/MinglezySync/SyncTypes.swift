import CryptoKit
import Foundation
import MinglezyCore

/// Les sortes d'éléments qui voyagent vers iCloud.
public enum SyncKind: String, Sendable, Codable, CaseIterable {
    case note
    case task
    case space
    case attachment
    case smartFolder
    /// Les listes intelligentes de tâches (décision D128).
    case smartTaskList
    /// Les clés des notes verrouillées, chiffrées par le mot de passe (décision D97). Un seul élément.
    case noteLock

    /// Le nom du type d'enregistrement CloudKit.
    public var recordType: String {
        switch self {
        case .note: "Note"
        case .task: "Task"
        case .space: "Space"
        case .attachment: "Attachment"
        case .smartFolder: "SmartFolder"
        case .smartTaskList: "SmartTaskList"
        case .noteLock: "NoteLock"
        }
    }

    public init?(recordType: String) {
        guard let kind = Self.allCases.first(where: { $0.recordType == recordType }) else { return nil }
        self = kind
    }

    /// Les champs qui contiennent du texte de l'utilisateur. CloudKit les chiffre de bout en bout.
    public var encryptedFields: Set<String> {
        switch self {
        case .note: ["title", "blocks"]
        // La liste d'éléments est du texte de l'utilisateur, comme le titre : chiffrée de bout en bout (D147).
        case .task: ["title", "details", "checklist"]
        case .space: ["name"]
        case .attachment: []
        case .smartFolder: ["name", "rules"]
        case .smartTaskList: ["name", "rules"]
        // Déjà chiffrées par le mot de passe. Le chiffrement de bout en bout de CloudKit est une seconde couche.
        case .noteLock: ["keys"]
        }
    }

    /// Les champs qui forment le contenu d'une note. Modifiés des deux côtés, ils ne sont jamais fusionnés :
    /// les deux versions sont gardées.
    var contentFields: Set<String> {
        self == .note ? ["title", "blocks"] : []
    }
}

/// Identifie un élément synchronisé : sa sorte et son identifiant.
public struct RecordKey: Hashable, Sendable, Codable {
    public let kind: SyncKind
    public let id: UUID

    public init(_ kind: SyncKind, _ id: UUID) {
        self.kind = kind
        self.id = id
    }
}

/// Une valeur de champ, indépendante de CloudKit et de la base. Les dates sont en millisecondes,
/// comme dans la base (décision D8), pour que deux valeurs identiques soient toujours égales.
public enum SyncValue: Sendable, Equatable, Hashable, Codable {
    case text(String)
    case integer(Int64)
    case real(Double)
    case date(milliseconds: Int64)
    case flag(Bool)
    case id(UUID)
    /// Empreinte d'un long texte, utilisée seulement dans l'ancêtre commun gardé en base.
    case digest(String)

    public static func date(_ date: Date) -> SyncValue {
        .date(milliseconds: Int64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    /// Forme gardée comme ancêtre commun : un long texte est remplacé par son empreinte, car on a seulement
    /// besoin de savoir s'il a changé, pas de le relire.
    var compact: SyncValue {
        guard case .text(let text) = self, text.utf8.count > 64 else { return self }
        let hash = SHA256.hash(data: Data(text.utf8))
        return .digest(hash.map { String(format: "%02x", $0) }.joined())
    }

    /// Le texte, si la valeur en est un.
    var textValue: String? {
        if case .text(let value) = self { value } else { nil }
    }

    /// Un ordre stable pour départager deux valeurs, le même sur tous les appareils.
    var sortKey: String {
        switch self {
        case .text(let value), .digest(let value): "t\(value)"
        case .integer(let value): "i\(value)"
        case .real(let value): "r\(value)"
        case .date(let value): "d\(value)"
        case .flag(let value): "f\(value ? 1 : 0)"
        case .id(let value): "u\(value.uuidString)"
        }
    }
}

public typealias SyncFields = [String: SyncValue]

extension Dictionary where Key == String, Value == SyncValue {
    var compact: SyncFields { mapValues(\.compact) }

    func text(_ key: String) -> String? {
        if case .text(let value) = self[key] { value } else { nil }
    }

    func integer(_ key: String) -> Int? {
        if case .integer(let value) = self[key] { Int(value) } else { nil }
    }

    func real(_ key: String) -> Double? {
        if case .real(let value) = self[key] { value } else { nil }
    }

    func flag(_ key: String) -> Bool? {
        if case .flag(let value) = self[key] { value } else { nil }
    }

    func uuid(_ key: String) -> UUID? {
        if case .id(let value) = self[key] { value } else { nil }
    }

    func date(_ key: String) -> Date? {
        if case .date(let milliseconds) = self[key] { Date(timeIntervalSince1970: Double(milliseconds) / 1000) } else { nil }
    }

    /// Le moment de la dernière modification, en millisecondes. Sert à départager les conflits.
    var updatedAtMilliseconds: Int64 {
        if case .date(let milliseconds) = self["updatedAt"] { milliseconds } else { 0 }
    }
}

/// Un élément prêt à voyager : ses champs, son fichier éventuel (l'image d'une pièce jointe)
/// et les métadonnées du serveur (opaques pour le reste de l'app).
public struct SyncRecord: Sendable, Equatable {
    public var key: RecordKey
    public var fields: SyncFields
    public var assetURL: URL?
    public var systemFields: Data?
    /// D'où vient l'élément quand il n'est pas à soi : la zone d'une autre personne (décision D113). Opaque ici, la couche CloudKit
    /// l'écrit et le relit. Vide pour tout ce qui est dans la zone de l'utilisateur.
    public var origin: String?
    /// Le partage auquel l'élément appartient comme racine (la note partagée), s'il y en a un. Opaque ici.
    public var shareToken: String?
    /// La personne qui a modifié l'élément en dernier, pour l'activité du partage (décision D113). Identifiant opaque, le même que
    /// celui des personnes du partage. Vide quand c'est l'utilisateur lui-même, ou quand le serveur ne le dit pas.
    public var modifiedBy: String?

    public init(
        key: RecordKey,
        fields: SyncFields,
        assetURL: URL? = nil,
        systemFields: Data? = nil,
        origin: String? = nil,
        shareToken: String? = nil,
        modifiedBy: String? = nil
    ) {
        self.key = key
        self.fields = fields
        self.assetURL = assetURL
        self.systemFields = systemFields
        self.origin = origin
        self.shareToken = shareToken
        self.modifiedBy = modifiedBy
    }
}

/// L'état d'un partage tel que le transport le décrit : qui est dedans, et ce que l'utilisateur peut y faire (décision D113).
/// Il peut arriver avant ou après la note qu'il concerne : le magasin le garde et l'applique dans les deux cas.
public struct ShareSnapshot: Sendable, Equatable, Codable {
    public var token: String
    /// Le droit de l'utilisateur sur l'élément partagé.
    public var role: ShareRole
    public var participants: [SharedPerson]

    public init(token: String, role: ShareRole, participants: [SharedPerson]) {
        self.token = token
        self.role = role
        self.participants = participants
    }
}

/// Un changement local qui attend d'être envoyé.
public struct PendingChange: Sendable, Equatable, Hashable {
    public enum Operation: String, Sendable {
        case save
        case delete
    }

    public let key: RecordKey
    public let operation: Operation

    public init(key: RecordKey, operation: Operation) {
        self.key = key
        self.operation = operation
    }
}
