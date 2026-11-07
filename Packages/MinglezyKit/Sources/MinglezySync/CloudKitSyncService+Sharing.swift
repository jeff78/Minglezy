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
    public func isAvailable() async -> Bool {
        engine != nil && sharedEngine != nil
    }

    @MainActor
    public func sharingController(forNote id: UUID, title: String) async -> UIViewController? {
        guard await isAvailable() else { return nil }
        let container = container
        let delegate = ShareControllerDelegate(title: title) { [weak self] in
            Task { await self?.syncNow() }
        } onStop: { [weak self] token in
            Task { try? await self?.store.removeShare(token: token) }
        }

        let controller: UICloudSharingController
        if let share = await existingShare(forNote: id) {
            controller = UICloudSharingController(share: share, container: container)
            delegate.token = share.recordID.recordName
        } else {
            controller = UICloudSharingController { [weak self] _, completion in
                Task {
                    do {
                        guard let share = try await self?.createShare(forNote: id, title: title) else {
                            throw SharingFailure.unavailable
                        }
                        await MainActor.run { delegate.token = share.recordID.recordName }
                        completion(share, container, nil)
                    } catch {
                        completion(nil, container, error)
                    }
                }
            }
        }
        // Seulement des invitations nominatives : pas de lien public que n'importe qui pourrait ouvrir.
        controller.availablePermissions = [.allowPrivate, .allowReadOnly, .allowReadWrite]
        controller.delegate = delegate
        // Le contrôleur ne retient pas son délégué.
        objc_setAssociatedObject(controller, &Self.delegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return controller
    }

    nonisolated(unsafe) private static var delegateKey = 0

    public func leave(noteId: UUID) async -> Bool {
        guard let info = try? await store.shareDetails(forNote: noteId), info.isReceived,
            let token = info.shareToken, let origin = info.origin
        else { return false }
        let shareID = CKRecord.ID(recordName: token, zoneID: CloudKitMapping.zoneID(origin: origin))
        do {
            // Un invité quitte un partage en supprimant l'enregistrement du partage de la base partagée.
            _ = try await container.sharedCloudDatabase.deleteRecord(withID: shareID)
        } catch let error as CKError where error.code == .unknownItem {
            // Déjà quitté ou arrêté : la note doit quand même partir d'ici.
        } catch {
            logger.error("Départ du partage impossible : \(error.localizedDescription, privacy: .public)")
            return false
        }
        try? await store.removeShare(token: token)
        return true
    }

    /// L'utilisateur a ouvert une invitation. Renvoie faux si elle n'a pas pu être acceptée : synchronisation éteinte, ou erreur.
    public func accept(_ metadata: CKShare.Metadata) async -> Bool {
        guard let sharedEngine else { return false }
        do {
            _ = try await container.accept(metadata)
            try await sharedEngine.fetchChanges()
            return true
        } catch {
            logger.error("Invitation non acceptée : \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    // MARK: - Créer ou retrouver le partage

    private func existingShare(forNote id: UUID) async -> CKShare? {
        guard let info = try? await store.shareDetails(forNote: id), let token = info.shareToken else { return nil }
        let database = info.isReceived ? container.sharedCloudDatabase : container.privateCloudDatabase
        let recordID = CKRecord.ID(recordName: token, zoneID: CloudKitMapping.zoneID(origin: info.isReceived ? info.origin : nil))
        return try? await database.record(for: recordID) as? CKShare
    }

    /// Crée le `CKShare` d'une note à soi. La note et ses pièces jointes doivent déjà être sur le serveur, et les pièces
    /// jointes doivent porter leur lien `parent` pour entrer dans le partage : on les renvoie d'abord.
    func createShare(forNote id: UUID, title: String) async throws -> CKShare {
        guard let engine else { throw SharingFailure.unavailable }
        try await store.queueAttachments(ofNote: id)
        try await engine.sendChanges()

        let key = RecordKey(.note, id)
        guard let outgoing = try await store.outgoing([key])[key] else { throw SharingFailure.unavailable }
        let root = CloudKitMapping.record(from: outgoing)
        let share = CKShare(rootRecord: root)
        share[CKShare.SystemFieldKey.title] = title
        share.publicPermission = .none

        let result = try await container.privateCloudDatabase.modifyRecords(saving: [root, share], deleting: [])
        guard case .success(let savedRoot)? = result.saveResults[root.recordID],
            case .success(let savedShare)? = result.saveResults[share.recordID], let savedShare = savedShare as? CKShare
        else { throw SharingFailure.notSaved }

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

/// Le délégué de l'écran de partage du système : le titre de l'invitation, et ce qui se passe quand on arrête de partager.
@MainActor
final class ShareControllerDelegate: NSObject, UICloudSharingControllerDelegate {
    let title: String
    var token: String?
    private let onSave: @Sendable () -> Void
    private let onStop: @Sendable (String) -> Void

    init(title: String, onSave: @escaping @Sendable () -> Void, onStop: @escaping @Sendable (String) -> Void) {
        self.title = title
        self.onSave = onSave
        self.onStop = onStop
    }

    func itemTitle(for csc: UICloudSharingController) -> String? { title }

    func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: any Error) {}

    func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) { onSave() }

    /// Le propriétaire a arrêté de partager, ou un invité a quitté depuis cet écran.
    func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) {
        if let token { onStop(token) }
    }
}
