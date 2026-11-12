import Foundation

#if canImport(UIKit)
    import UIKit
#endif

/// Ce que l'app demande au partage. Le transport (CloudKit) vit dans `MinglezySync`, les écrans ne connaissent que ce protocole
/// et n'importent jamais `CloudKit` (décision D113, G : un autre transport pourra venir plus tard, pour Android par exemple).
public protocol SharingControlling: Sendable {
    /// Vrai si le partage est disponible : synchronisation allumée et compte connecté.
    func isAvailable() async -> Bool

    #if canImport(UIKit)
        /// L'écran de partage du système pour cette note : inviter, choisir lecture ou modification, retirer quelqu'un.
        /// `nil` si le partage n'est pas disponible. La note doit pouvoir être partagée (`ShareRepository.blocker`).
        @MainActor func sharingController(forNote id: UUID, title: String) async -> UIViewController?
    #endif

    #if canImport(UIKit)
        /// L'écran de partage du système pour ce dossier. `nil` si le partage n'est pas disponible.
        @MainActor func sharingController(forSpace id: UUID, title: String) async -> UIViewController?
    #endif

    /// L'adresse d'invitation du partage de cette note, à envoyer par le canal de son choix. Elle n'ouvre le partage qu'aux
    /// personnes déjà invitées. `nil` sans partage, ou si le serveur n'a pas (encore) donné d'adresse.
    func invitationURL(forNote id: UUID) async -> URL?

    /// L'adresse d'invitation du partage de ce dossier.
    func invitationURL(forSpace id: UUID) async -> URL?

    /// Quitte un dossier reçu : il disparaît d'ici avec ce qu'il contient, les autres le gardent.
    func leave(spaceId: UUID) async -> Bool

    /// Quitte une note reçue : elle disparaît de cet iPhone seulement, les autres personnes la gardent (décision D113, B).
    /// Renvoie `false` si le départ n'a pas pu avoir lieu, par exemple sans réseau.
    func leave(noteId: UUID) async -> Bool
}

/// Partage absent, pour les aperçus et les tests.
public struct NoSharing: SharingControlling {
    public init() {}
    public func isAvailable() async -> Bool { false }
    #if canImport(UIKit)
        @MainActor public func sharingController(forNote id: UUID, title: String) async -> UIViewController? { nil }
    #endif
    public func invitationURL(forNote id: UUID) async -> URL? { nil }
    public func invitationURL(forSpace id: UUID) async -> URL? { nil }
    public func leave(noteId: UUID) async -> Bool { false }
    public func leave(spaceId: UUID) async -> Bool { false }
    #if canImport(UIKit)
        @MainActor public func sharingController(forSpace id: UUID, title: String) async -> UIViewController? { nil }
    #endif
}
