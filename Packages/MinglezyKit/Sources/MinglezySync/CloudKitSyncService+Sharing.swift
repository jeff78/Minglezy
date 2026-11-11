import CloudKit
import Foundation
import MinglezyCore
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
        let options = CKAllowedSharingOptions(
            allowedParticipantPermissionOptions: .any,
            // Seulement des invitations nominatives : pas de lien public que n'importe qui pourrait ouvrir.
            allowedParticipantAccessOptions: .specifiedRecipientsOnly
        )
        let provider = NSItemProvider()
        if let share = await existingShare(for: target) {
            // Le propriétaire gère les personnes, un invité voit les réglages et peut quitter.
            provider.registerCKShare(share, container: container, allowedSharingOptions: options)
        } else {
            provider.registerCKShare(container: container, allowedSharingOptions: options) { [weak self] in
                do {
                    guard let share = try await self?.createShare(for: target, title: title) else { throw SharingFailure.unavailable }
                    return share
                } catch {
                    self?.logger.error("Création du partage impossible : \(Self.describe(error), privacy: .public)")
                    throw error
                }
            }
        }
        let controller = UIActivityViewController(activityItemsConfiguration: UIActivityItemsConfiguration(itemProviders: [provider]))
        // « Copier le lien » échoue chaque fois (« No optionsGroups provided to addToCloudKitSharing », « Aucun lien n'a pu être
        // créé »), avec ou sans personne invitée, sur le simulateur (D149). On n'offre que « Accorder l'accès », qui ajoute des personnes.
        controller.excludedActivityTypes = [.collaborationCopyLink]
        controller.completionWithItemsHandler = { [weak self] _, completed, _, error in
            if let error { self?.logger.error("Partage non terminé : \(Self.describe(error), privacy: .public)") }
            if completed { Task { await self?.syncNow() } }
        }
        return controller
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
        let root = CloudKitMapping.record(from: outgoing)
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
