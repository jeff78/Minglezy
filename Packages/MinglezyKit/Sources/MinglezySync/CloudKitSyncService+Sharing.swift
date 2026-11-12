import CloudKit
import Foundation
import MinglezyCore
import ObjectiveC
import UIKit

/// Le partage d'une note par CloudKit (décision D113). Tout ce qui est propre à CloudKit est ici : un autre transport pourra
/// remplacer ce fichier sans toucher aux écrans, qui ne voient que `SharingControlling`.
///
/// **Jamais essayé contre le vrai CloudKit** : il faut deux comptes iCloud et un conteneur déployé (essai prévu à la fin du développement).
/// Le code est écrit d'après la documentation d'Apple (`CKShare`, `UICloudSharingController`, `CKSyncEngine` sur la base partagée).
extension CloudKitSyncService: SharingControlling {
    /// Ce qu'on partage : une note ou un dossier.
    enum ShareTarget {
        case note(UUID)
        case space(UUID)

        var key: RecordKey {
            switch self {
            case .note(let id): RecordKey(.note, id)
            case .space(let id): RecordKey(.space, id)
            }
        }
    }

    public func isAvailable() async -> Bool {
        engine != nil && sharedEngine != nil
    }

    @MainActor
    public func sharingController(forNote id: UUID, title: String) async -> UIViewController? {
        await makeSharingController(for: .note(id), title: title)
    }

    @MainActor
    public func sharingController(forSpace id: UUID, title: String) async -> UIViewController? {
        await makeSharingController(for: .space(id), title: title)
    }

    @MainActor
    private func makeSharingController(for target: ShareTarget, title: String) async -> UIViewController? {
        guard await isAvailable() else { return nil }
        let container = container
        // `UICloudSharingController(preparationHandler:)` est déprécié depuis iOS 17 : Apple demande la feuille de partage ordinaire, avec
        // le `CKShare` enregistré sur un `NSItemProvider` et ses options (D149). Ce changement n'est pas ce qui a réglé l'erreur vue
        // sur le simulateur (voir « Copier le lien » plus bas) : il suit seulement la documentation.
        // Le partage reste nominatif (D114, pas de lien public). La feuille propose en plus de laisser une personne non invitée
        // demander l'accès : le propriétaire le règle lui-même dans les options (D150). On ne le fixe PAS sur le `CKShare` à sa
        // création : `CKShare.allowsAccessRequests` lève une exception tant que le propriétaire n'est pas connu, ce qui a fait
        // planter l'app (12 novembre 2026).
        let options = CKAllowedSharingOptions(
            allowedParticipantPermissionOptions: .any,
            allowedParticipantAccessOptions: .specifiedRecipientsOnly
        )
        options.allowsAccessRequests = true
        // Un partage qui existe : l'écran du système liste les personnes, change le droit de chacune, en retire, et arrête le partage.
        // Je n'ai pas pu vérifier ce que la feuille ordinaire offre au propriétaire pour cela : on garde l'écran qu'on connaît (D149).
        if let share = await existingShare(for: target) {
            let delegate = ShareControllerDelegate(title: title) { [weak self] in
                Task { await self?.syncNow() }
            } onStop: { [weak self] token in
                Task { try? await self?.store.removeShare(token: token) }
            } onFailure: { [weak self] error in
                self?.logger.error("Partage non enregistré par l'écran du système : \(Self.describe(error), privacy: .public)")
            }
            delegate.token = share.recordID.recordName
            let manager = UICloudSharingController(share: share, container: container)
            manager.availablePermissions = [.allowPrivate, .allowReadOnly, .allowReadWrite]
            manager.delegate = delegate
            // Le contrôleur ne retient pas son délégué.
            objc_setAssociatedObject(manager, &Self.delegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            return manager
        }

        let provider = NSItemProvider()
        provider.registerCKShare(container: container, allowedSharingOptions: options) { [weak self] in
            do {
                guard let share = try await self?.createShare(for: target, title: title) else { throw SharingFailure.unavailable }
                return share
            } catch {
                self?.logger.error("Création du partage impossible : \(Self.describe(error), privacy: .public)")
                throw error
            }
        }
        let controller = UIActivityViewController(activityItemsConfiguration: UIActivityItemsConfiguration(itemProviders: [provider]))
        controller.completionWithItemsHandler = { [weak self] _, completed, _, error in
            if let error { self?.logger.error("Partage non terminé : \(Self.describe(error), privacy: .public)") }
            if completed { Task { await self?.syncNow() } }
        }
        return controller
    }

    nonisolated(unsafe) private static var delegateKey = 0

    public func invitationURL(forNote id: UUID) async -> URL? { await invitationURL(for: .note(id)) }

    public func invitationURL(forSpace id: UUID) async -> URL? { await invitationURL(for: .space(id)) }

    /// L'adresse que CloudKit donne au partage une fois enregistré (`CKShare.url`).
    private func invitationURL(for target: ShareTarget) async -> URL? {
        guard let share = await existingShare(for: target) else { return nil }
        if share.url == nil { logger.error("Le partage n'a pas d'adresse d'invitation sur le serveur") }
        return share.url
    }

    public func leave(noteId: UUID) async -> Bool {
        await leave(info: try? await store.shareDetails(forNote: noteId))
    }

    public func leave(spaceId: UUID) async -> Bool {
        await leave(info: try? await store.shareDetails(forSpace: spaceId))
    }

    /// Quitte le partage dont `info` est la racine : un invité le quitte en supprimant l'enregistrement du partage de la base partagée.
    private func leave(info: ShareInfo?) async -> Bool {
        guard let info, info.isReceived, let token = info.shareToken, let origin = info.origin else { return false }
        let shareID = CKRecord.ID(recordName: token, zoneID: CloudKitMapping.zoneID(origin: origin))
        do {
            _ = try await container.sharedCloudDatabase.deleteRecord(withID: shareID)
        } catch let error as CKError where error.code == .unknownItem {
            // Déjà quitté ou arrêté : ce qui était reçu doit quand même partir d'ici.
        } catch {
            logger.error("Départ du partage impossible : \(error.localizedDescription, privacy: .public)")
            return false
        }
        try? await store.removeShare(token: token)
        return true
    }

    /// L'utilisateur a ouvert une invitation. Renvoie faux si elle n'a pas pu être acceptée : synchronisation éteinte, ou erreur.
    public func accept(_ metadata: CKShare.Metadata) async -> Bool {
        // Ouverte app fermée, l'invitation arrive avant le démarrage du moteur : on l'accepte quand même si la synchronisation
        // est allumée. Le moteur des partages récupère la nouvelle zone à son démarrage (D147).
        let enabled = sharedEngine != nil ? true : await isEnabled()
        guard enabled else { return false }
        do {
            _ = try await container.accept(metadata)
            try await sharedEngine?.fetchChanges()
            return true
        } catch {
            logger.error("Invitation non acceptée : \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    // MARK: - Créer ou retrouver le partage

    private func existingShare(for target: ShareTarget) async -> CKShare? {
        let details: ShareInfo?
        switch target {
        case .note(let id): details = try? await store.shareDetails(forNote: id)
        case .space(let id): details = try? await store.shareDetails(forSpace: id)
        }
        guard let info = details, let token = info.shareToken else { return nil }
        let database = info.isReceived ? container.sharedCloudDatabase : container.privateCloudDatabase
        let recordID = CKRecord.ID(recordName: token, zoneID: CloudKitMapping.zoneID(origin: info.isReceived ? info.origin : nil))
        do {
            let share = try await database.record(for: recordID) as? CKShare
            let count = share?.participants.count ?? 0
            logger.notice("Partage retrouvé sur le serveur : \(count) personne(s), dont le propriétaire")
            return share
        } catch {
            // Sans le partage du serveur, l'écran du système en crée un nouveau, que CloudKit refuse pour un élément déjà partagé.
            logger.error("Partage connu mais introuvable sur le serveur : \(Self.describe(error), privacy: .public)")
            return nil
        }
    }

    /// Le détail d'une erreur CloudKit : son code, et pour un échec partiel, l'erreur de chaque enregistrement.
    static func describe(_ error: any Error) -> String {
        guard let error = error as? CKError else { return String(describing: error) }
        var text = "CKError \(error.code.rawValue) (\(error.code))"
        if let partial = error.partialErrorsByItemID, !partial.isEmpty {
            text += " " + partial.values.map { String(describing: ($0 as? CKError)?.code ?? .internalError) }.joined(separator: ", ")
        }
        return text + " " + error.localizedDescription
    }

    /// Crée le `CKShare` d'une note ou d'un dossier à soi. Ce qui est dedans doit déjà être sur le serveur, et porter son lien
    /// `parent` pour entrer dans le partage : on le renvoie d'abord.
    func createShare(for target: ShareTarget, title: String) async throws -> CKShare {
        guard let engine else { throw SharingFailure.unavailable }
        switch target {
        case .note(let id): try await store.queueHierarchy(ofNote: id)
        case .space(let id): try await store.queueHierarchy(ofSpace: id)
        }
        try await engine.sendChanges()

        let key = target.key
        guard let outgoing = try await store.outgoing([key])[key] else { throw SharingFailure.unavailable }
        // La version du serveur, relue maintenant : le moteur vient de l'envoyer, mais son accusé n'est pas encore reçu, et nos
        // métadonnées locales gardent l'ancien numéro de version. Enregistrée avec elles, la racine était refusée (« client oplock
        // error », CKError 14) et le partage avec elle (« Atomic failure », CKError 22).
        let root: CKRecord
        do {
            root = try await container.privateCloudDatabase.record(for: CloudKitMapping.recordID(for: key))
        } catch let error as CKError where error.code == .unknownItem {
            root = CloudKitMapping.record(from: outgoing)
        }
        let share = CKShare(rootRecord: root)
        share[CKShare.SystemFieldKey.title] = title
        share.publicPermission = .none

        let result = try await container.privateCloudDatabase.modifyRecords(saving: [root, share], deleting: [])
        guard case .success(let savedRoot)? = result.saveResults[root.recordID],
            case .success(let savedShare)? = result.saveResults[share.recordID], let savedShare = savedShare as? CKShare
        else {
            for (id, saved) in result.saveResults {
                if case .failure(let error) = saved {
                    logger.error("Enregistrement du partage refusé pour \(id.recordName, privacy: .public) : \(Self.describe(error), privacy: .public)")
                }
            }
            throw SharingFailure.notSaved
        }
        logger.notice("Partage créé : \(savedShare.recordID.recordName, privacy: .public)")
        if let record = CloudKitMapping.syncRecord(from: savedRoot) {
            try await store.didSave([record])
            try await store.apply(saves: [record])
        }
        try await store.applyShare(CloudKitMapping.snapshot(from: savedShare))
        return savedShare
    }
}

enum SharingFailure: Error {
    case unavailable
    case notSaved
}

/// Le délégué de l'écran de gestion d'un partage existant : le titre de l'invitation, et ce qui se passe quand on arrête de partager.
@MainActor
final class ShareControllerDelegate: NSObject, UICloudSharingControllerDelegate {
    let title: String
    var token: String?
    private let onSave: @Sendable () -> Void
    private let onStop: @Sendable (String) -> Void
    private let onFailure: @Sendable (any Error) -> Void

    init(
        title: String,
        onSave: @escaping @Sendable () -> Void,
        onStop: @escaping @Sendable (String) -> Void,
        onFailure: @escaping @Sendable (any Error) -> Void
    ) {
        self.title = title
        self.onSave = onSave
        self.onStop = onStop
        self.onFailure = onFailure
    }

    func itemTitle(for csc: UICloudSharingController) -> String? { title }

    /// L'écran du système n'a pas pu enregistrer le partage ou ses personnes : c'est ici qu'on le sait.
    func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: any Error) { onFailure(error) }

    /// Une personne a été ajoutée, retirée, ou son droit a changé.
    func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) { onSave() }

    /// Le propriétaire a arrêté de partager, ou un invité a quitté depuis cet écran.
    func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
        if let token { onStop(token) }
    }
}
