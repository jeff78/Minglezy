import Foundation
import GRDB

/// Ce que l'utilisateur a le droit de faire d'un élément partagé (décision D113).
public enum ShareRole: String, Codable, Sendable, Equatable {
    /// L'élément est à lui : il le partage avec d'autres.
    case owner
    case readWrite
    case readOnly

    public var canEdit: Bool { self != .readOnly }
}

/// Une personne d'un partage. Forme neutre, sans rien de CloudKit : un identifiant opaque et un nom à afficher (décision D113, G).
public struct SharedPerson: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var role: ShareRole
    /// Vrai pour l'utilisateur lui-même.
    public var isCurrentUser: Bool

    public init(id: String, name: String, role: ShareRole, isCurrentUser: Bool = false) {
        self.id = id
        self.name = name
        self.role = role
        self.isCurrentUser = isCurrentUser
    }

    /// Le nom d'une personne dont iCloud ne donne ni le nom, ni l'adresse, ni le numéro.
    public static var guestName: String { String(localized: "Invité", bundle: .minglezyCore) }
}

/// L'état de partage d'un élément. Sans ligne, l'élément n'est pas partagé.
public struct ShareInfo: Codable, Sendable, Equatable, Identifiable {
    public var itemId: UUID
    /// La sorte de racine du partage : « note » ou « space » (un dossier).
    public var kind: String
    public var role: ShareRole
    /// D'où vient l'élément. Vide pour ce qui est à soi. Opaque hors de la couche de transport.
    public var origin: String?
    /// L'identifiant du partage chez le transport (le nom du `CKShare`). Opaque.
    public var shareToken: String?
    public var participants: [SharedPerson]

    public var id: UUID { itemId }

    /// Les deux sortes de racine d'un partage.
    public static let noteKind = "note"
    public static let spaceKind = "space"

    public init(
        itemId: UUID,
        kind: String = ShareInfo.noteKind,
        role: ShareRole,
        origin: String? = nil,
        shareToken: String? = nil,
        participants: [SharedPerson] = []
    ) {
        self.itemId = itemId
        self.kind = kind
        self.role = role
        self.origin = origin
        self.shareToken = shareToken
        self.participants = participants
    }

    /// Vrai si l'élément appartient à quelqu'un d'autre.
    public var isReceived: Bool { role != .owner }
    public var canEdit: Bool { role.canEdit }
}

extension ShareInfo: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "shareInfo"
}

/// Pourquoi une note ne peut pas être partagée.
public enum ShareBlocker: Sendable, Equatable {
    /// Le contenu est chiffré par le mot de passe de l'utilisateur : personne d'autre ne pourrait le lire.
    case locked
    /// Une case est liée à une tâche (D60) : la tâche n'est pas dans le partage.
    case linkedTasks
    /// La note appartient à quelqu'un d'autre : seul le propriétaire gère les personnes.
    case received
    /// La note est dans un dossier partagé : elle est déjà partagée avec lui.
    case inSharedFolder
    /// Le dossier est dans un dossier partagé, ou contient un dossier ou une note déjà partagés à part : un élément n'appartient
    /// qu'à un partage.
    case containsShared
    /// La note est à la corbeille.
    case trashed

    /// La phrase affichée à l'utilisateur.
    public var message: String {
        switch self {
        case .locked: String(localized: "Cette note est verrouillée. Déverrouille-la pour la partager.", bundle: .minglezyCore)
        case .linkedTasks: String(localized: "Cette note contient des tâches. Retire leur lien pour la partager.", bundle: .minglezyCore)
        case .received:
            String(
                localized: "Cet élément t'a été partagé. Seule la personne qui l'a créé peut gérer son partage.",
                bundle: .minglezyCore
            )
        case .inSharedFolder:
            String(
                localized: "Cette note fait déjà partie d'un dossier partagé. Partage ou quitte plutôt ce dossier.",
                bundle: .minglezyCore
            )
        case .containsShared:
            String(
                localized: "Ce dossier contient déjà un partage à part, ou se trouve dans un dossier partagé. Arrête ce partage d'abord.",
                bundle: .minglezyCore
            )
        case .trashed: String(localized: "Cet élément est dans les suppressions récentes.", bundle: .minglezyCore)
        }
    }
}

/// Une écriture refusée parce que l'utilisateur n'a qu'un droit de lecture.
public struct ReadOnlyError: Error, Equatable, LocalizedError {
    public init() {}
    public var errorDescription: String? { String(localized: "Tu peux lire cette note, pas la modifier.", bundle: .minglezyCore) }
}
