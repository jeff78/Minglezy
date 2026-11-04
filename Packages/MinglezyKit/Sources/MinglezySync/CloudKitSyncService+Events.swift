import CloudKit
import Foundation
import MinglezyCore

/// Le délégué de `CKSyncEngine` : il traduit chaque événement du moteur en appel au `SyncStore`.
extension CloudKitSyncService {
    // MARK: - CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // Un moteur arrêté (changement de compte, synchronisation coupée) peut encore livrer des événements :
        // ils ne doivent ni réenregistrer un état périmé ni toucher aux données.
        guard syncEngine === engine else { return }
        switch event {
        case .stateUpdate(let update):
            // Après des changements reçus mais non appliqués, l'état n'est plus gardé (voir `handleFetched`).
            guard !discardsEngineState else { return }
            if let data = try? JSONEncoder().encode(update.stateSerialization) {
                try? await store.setMeta(MetaKey.engineState, data)
            }
        case .accountChange(let change):
            await handleAccountChange(change)
        case .fetchedDatabaseChanges(let changes):
            await handleDatabaseChanges(changes)
        case .fetchedRecordZoneChanges(let changes):
            await handleFetched(changes)
        case .sentRecordZoneChanges(let sent):
            await handleSent(sent)
        default:
            handleProgress(event, of: syncEngine)
        }
    }

    /// Les événements qui ne portent pas de données : début et fin d'un échange, zone non créée.
    private func handleProgress(_ event: CKSyncEngine.Event, of syncEngine: CKSyncEngine) {
        switch event {
        case .sentDatabaseChanges(let sent):
            for failure in sent.failedZoneSaves {
                logger.error("Zone non créée : \(failure.error.localizedDescription, privacy: .public)")
                noteFailure(failure.error)
            }
        case .willFetchChanges, .willSendChanges:
            if isOnline, problem == nil { broadcaster.send(.syncing) }
        case .didFetchRecordZoneChanges(let done):
            if let error = done.error { noteFailure(error) }
        case .didFetchChanges, .didSendChanges:
            finishRound(of: syncEngine)
        default:
            break
        }
    }

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard syncEngine === engine else { return nil }
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }.prefix(Self.batchSize)
        guard !pending.isEmpty else { return nil }

        // Le moteur ne connaît que des identifiants : on retrouve la sorte de chaque élément dans notre file.
        let known = (try? await store.pendingChanges()) ?? []
        let keysById = Dictionary(known.map { ($0.key.id, $0.key) }, uniquingKeysWith: { first, _ in first })
        var keys: [RecordKey] = []
        for change in pending {
            if case .saveRecord(let recordID) = change, let id = CloudKitMapping.id(of: recordID), let key = keysById[id] {
                keys.append(key)
            }
        }
        let outgoing = (try? await store.outgoing(keys)) ?? [:]
        var built: [CKRecord.ID: CKRecord] = [:]
        for record in outgoing.values where fits(record) {
            built[CloudKitMapping.recordID(for: record.key)] = CloudKitMapping.record(from: record)
        }
        let records = built

        // Un élément mis de côté reste en attente dans le moteur, hors du lot : il partira quand il aura été raccourci.
        let sendable = pending.filter { change in
            guard case .saveRecord(let recordID) = change, let id = CloudKitMapping.id(of: recordID) else { return true }
            return oversized[id] == nil
        }
        guard !sendable.isEmpty else { return nil }
        // Un envoi sans enregistrement (élément disparu) est abandonné par le moteur.
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: Array(sendable)) { records[$0] }
    }

    /// Faux pour un élément trop gros pour CloudKit, même compressé : le serveur le refuserait, et il pourrait être
    /// renvoyé sans fin. Il reste sur l'iPhone et les réglages le disent. Une version déjà mesurée ne l'est pas deux fois.
    func fits(_ record: SyncRecord) -> Bool {
        let version = record.fields.updatedAtMilliseconds
        if oversized[record.key.id] == version { return false }
        guard CloudKitMapping.fitsInOneRecord(record) else {
            logger.error("Élément trop gros pour un enregistrement iCloud, gardé sur l'iPhone")
            oversized[record.key.id] = version
            return false
        }
        oversized[record.key.id] = nil
        return true
    }

    // MARK: - Événements

    func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange) async {
        switch change.changeType {
        case .signIn:
            break
        case .signOut, .switchAccounts:
            // Les données de l'utilisateur restent sur l'iPhone. Elles repartiront vers le nouveau compte
            // et se fusionneront avec ce qu'il contient déjà.
            logger.notice("Changement de compte iCloud : les données locales sont conservées")
            await stopEngine()
            await forgetServer()
            await launchEngine()
        @unknown default:
            break
        }
    }

    func handleDatabaseChanges(_ changes: CKSyncEngine.Event.FetchedDatabaseChanges) async {
        for deletion in changes.deletions where deletion.zoneID == CloudKitMapping.zoneID {
            switch deletion.reason {
            case .encryptedDataReset:
                // iCloud a perdu les clés : on renvoie tout.
                logger.notice("Données iCloud chiffrées réinitialisées : tout est renvoyé")
                await stopEngine()
                await forgetServer()
                await launchEngine()
            case .deleted:
                // « Supprimer mes données iCloud » sur un autre appareil : on s'arrête sans rien effacer d'ici.
                await stopAfterCloudDeletion(.otherDevice)
            case .purged:
                // Effacées depuis la gestion du stockage d'iCloud, sur cet iPhone ou ailleurs.
                await stopAfterCloudDeletion(.iCloudSettings)
            @unknown default:
                break
            }
        }
    }

    /// Les données iCloud ont été effacées hors de cet appareil, ou depuis les réglages d'iCloud. On s'arrête sans rien
    /// effacer de l'iPhone, et rien ne repart vers iCloud tant que l'utilisateur ne rallume pas la synchronisation.
    func stopAfterCloudDeletion(_ source: CloudDataDeletion) async {
        logger.notice("Zone iCloud supprimée : synchronisation arrêtée, données locales conservées")
        await stopEngine()
        await forgetServer()
        try? await store.setMeta(MetaKey.isEnabled, Data("0".utf8))
        broadcaster.send(.cloudDataDeleted(source))
    }

    func handleFetched(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) async {
        let saves = changes.modifications.compactMap { CloudKitMapping.syncRecord(from: $0.record) }
        let deletions = changes.deletions.compactMap { CloudKitMapping.key(for: $0.recordID, recordType: $0.recordType) }
        do {
            let report = try await store.apply(saves: saves, deletions: deletions)
            if !report.conflictCopies.isEmpty {
                logger.notice("\(report.conflictCopies.count) copie(s) en conflit créée(s)")
            }
        } catch {
            logger.error("Changements iCloud non appliqués : \(error.localizedDescription, privacy: .public)")
            // Le moteur les croit reçus et ne les redonnerait jamais : cet iPhone resterait en retard sans le savoir.
            // On oublie où il en est, sans toucher aux versions connues : le prochain démarrage relit toute la zone,
            // et ce qui est déjà là ne change pas.
            discardsEngineState = true
            try? await store.setMeta(MetaKey.engineState, nil)
        }
    }

    func handleSent(_ sent: CKSyncEngine.Event.SentRecordZoneChanges) async {
        let saved = sent.savedRecords.compactMap { CloudKitMapping.syncRecord(from: $0) }
        do {
            try await store.didSave(saved)
            for record in saved {
                registered.remove(PendingChange(key: record.key, operation: .save))
            }
        } catch {
            logger.error("Accusé de réception non enregistré : \(error.localizedDescription, privacy: .public)")
        }
        if !saved.isEmpty { problem = nil }

        let deletedIds = sent.deletedRecordIDs.compactMap(CloudKitMapping.id(of:))
        // Un élément déjà absent du serveur est comme supprimé.
        let alreadyGone = sent.failedRecordDeletes.compactMap { id, error in
            error.code == .unknownItem ? CloudKitMapping.id(of: id) : nil
        }
        let allDeleted = Set(deletedIds + alreadyGone)
        if !allDeleted.isEmpty {
            try? await store.didDelete(recordIds: allDeleted)
            registered = registered.filter { !($0.operation == .delete && allDeleted.contains($0.key.id)) }
        }

        for failure in sent.failedRecordSaves {
            await handleFailedSave(failure.record, error: failure.error)
        }

        // Un élément modifié pendant son envoi reste dans la file, mais le moteur l'a oublié avec l'envoi réussi.
        // On le lui redonne tout de suite, sinon il attendrait la prochaine écriture ou le prochain lancement pour partir.
        if let pending = try? await store.pendingChanges() {
            register(pending)
        }
    }

    func handleFailedSave(_ record: CKRecord, error: any Error) async {
        switch CloudKitMapping.classify(error) {
        case .conflict(let server):
            // Quelqu'un a modifié l'élément ailleurs : on fusionne avec la version du serveur, puis on renvoie.
            if let remote = CloudKitMapping.syncRecord(from: server) {
                _ = try? await store.apply(saves: [remote])
                registered.remove(PendingChange(key: remote.key, operation: .save))
            }
            await requeue(record.recordID)
        case .unknownItem:
            // Le serveur a perdu l'élément : on le renvoie comme neuf.
            if let id = CloudKitMapping.id(of: record.recordID) {
                try? await store.forgetServerRecord(id: id)
            }
            await requeue(record.recordID)
        case .zoneNotFound:
            await handleMissingZone(for: record.recordID)
        case .zoneDeletedByUser:
            await stopAfterCloudDeletion(.iCloudSettings)
        case .quotaExceeded:
            problem = .quotaExceeded
            broadcaster.send(.quotaExceeded)
        case .retry:
            await requeue(record.recordID)
        case .transient:
            noteFailure(error)
        case .other:
            logger.error("Envoi refusé : \(error.localizedDescription, privacy: .public)")
            problem = .failed
        }
    }

    /// La zone n'existe pas. Si elle a déjà reçu cet élément, elle a été effacée depuis un autre appareil, et la recréer
    /// annulerait l'effacement voulu par l'utilisateur. Sinon, elle n'a jamais été créée : on la crée, puis on renvoie.
    func handleMissingZone(for recordID: CKRecord.ID) async {
        if let id = CloudKitMapping.id(of: recordID), (try? await store.hasServerRecord(id: id)) == true {
            await stopAfterCloudDeletion(.otherDevice)
            return
        }
        engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudKitMapping.zoneID))])
        await requeue(recordID)
    }

    // MARK: - État affiché

    func noteFailure(_ error: any Error) {
        if CloudKitMapping.isOffline(error) {
            problem = .offline
            broadcaster.send(.offline)
        } else if (error as? CKError)?.code == .quotaExceeded {
            problem = .quotaExceeded
            broadcaster.send(.quotaExceeded)
        }
    }

    /// Fin d'un échange : « à jour » s'il ne reste rien à envoyer et qu'aucun problème n'est en cours.
    func finishRound(of syncEngine: CKSyncEngine) {
        if let problem {
            broadcaster.send(problem)
        } else if !isOnline {
            broadcaster.send(.offline)
        } else if !oversized.isEmpty {
            broadcaster.send(.itemTooLarge)
        } else if syncEngine.state.pendingRecordZoneChanges.isEmpty, syncEngine.state.pendingDatabaseChanges.isEmpty {
            broadcaster.send(.upToDate(lastSync: .now))
        }
    }
}
