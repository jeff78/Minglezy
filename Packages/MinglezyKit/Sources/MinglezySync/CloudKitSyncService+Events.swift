import CloudKit
import Foundation
import MinglezyCore

/// Le délégué de `CKSyncEngine` : il traduit chaque événement du moteur en appel au `SyncStore`.
extension CloudKitSyncService {
    // MARK: - CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // Un moteur arrêté (changement de compte, synchronisation coupée) peut encore livrer des événements :
        // ils ne doivent ni réenregistrer un état périmé ni toucher aux données.
        let shared = syncEngine === sharedEngine
        guard syncEngine === engine || shared else { return }
        switch event {
        case .stateUpdate(let update):
            // Après des changements reçus mais non appliqués, l'état n'est plus gardé (voir `handleFetched`).
            guard !discardsEngineState else { return }
            if let data = try? JSONEncoder().encode(update.stateSerialization) {
                try? await store.setMeta(shared ? MetaKey.sharedEngineState : MetaKey.engineState, data)
            }
        case .accountChange(let change):
            // Les deux moteurs le signalent : une seule fois suffit.
            if !shared { await handleAccountChange(change) }
        case .fetchedDatabaseChanges(let changes):
            if shared {
                await handleSharedDatabaseChanges(changes)
            } else {
                await handleDatabaseChanges(changes)
            }
        case .fetchedRecordZoneChanges(let changes):
            await handleFetched(changes, shared: shared)
        case .sentRecordZoneChanges(let sent):
            await handleSent(sent, shared: shared)
        default:
            handleProgress(event, of: syncEngine)
        }
    }

    /// Les événements qui ne portent pas de données : début et fin d'un échange, zone non créée.
    private func handleProgress(_ event: CKSyncEngine.Event, of syncEngine: CKSyncEngine) {
        switch event {
        case .sentDatabaseChanges(let sent):
            // La zone existe de nouveau : une suppression signalée à partir de maintenant est une vraie (D168).
            if sent.savedZones.contains(where: { $0.zoneID == CloudKitMapping.zoneID }) { recreatesZone = false }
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
        // Les deux moteurs, celui de la base privée et celui des partages reçus, passent par ici (D113).
        guard syncEngine === engine || syncEngine === sharedEngine else { return nil }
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
            built[CloudKitMapping.recordID(for: record.key, origin: record.origin)] = CloudKitMapping.record(from: record)
        }
        let records = built

        // Un élément mis de côté reste en attente dans le moteur, hors du lot : il partira quand il aura été raccourci.
        let sendable = pending.filter { change in
            guard case .saveRecord(let recordID) = change, let id = CloudKitMapping.id(of: recordID) else { return true }
            return oversized[id] == nil
        }
        // Un envoi dont l'enregistrement ne se construit plus (élément disparu, déjà englobé par une version reçue) est retiré
        // du moteur. Sinon il resterait en tête de file à chaque lot, et l'état ne deviendrait jamais « À jour ».
        let orphans = sendable.filter { change in
            guard case .saveRecord(let recordID) = change else { return false }
            return records[recordID] == nil
        }
        if !orphans.isEmpty { syncEngine.state.remove(pendingRecordZoneChanges: Array(orphans)) }
        let batch = sendable.filter { change in
            guard case .saveRecord(let recordID) = change else { return true }
            return records[recordID] != nil
        }
        guard !batch.isEmpty else { return nil }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: Array(batch)) { records[$0] }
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
            // Les notes d'autres personnes étaient visibles pour l'ancien compte : elles ne le sont pas forcément pour le nouveau.
            // Elles ne sont pas à l'utilisateur, donc elles ne repartent pas avec ses données (décision D113).
            try? await store.removeReceived()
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
            case .deleted where recreatesZone, .purged where recreatesZone:
                // Le serveur rappelle, à la première lecture après l'allumage, la suppression qui avait arrêté la synchronisation.
                // L'utilisateur vient de demander de repartir : on recrée la zone au lieu de s'arrêter de nouveau (D168).
                logger.notice("Suppression de la zone signalée, mais d'avant l'allumage : la zone est recréée")
                await restartZoneAfterStaleDeletion()
            case .deleted:
                // « Supprimer mes données iCloud » sur un autre appareil : on s'arrête sans rien effacer d'ici.
                logger.notice("Arrêt demandé par le serveur : la zone est signalée supprimée (raison deleted)")
                await stopAfterCloudDeletion(.otherDevice)
            case .purged:
                // Effacées depuis la gestion du stockage d'iCloud, sur cet iPhone ou ailleurs.
                logger.notice("Arrêt demandé par le serveur : la zone est signalée supprimée (raison purged)")
                await stopAfterCloudDeletion(.iCloudSettings)
            @unknown default:
                break
            }
        }
    }

    /// Redemande la création de la zone et remet dans le moteur tout ce qui est à envoyer : il a pu oublier ses envois en
    /// apprenant que la zone avait disparu.
    func restartZoneAfterStaleDeletion() async {
        guard let engine else { return }
        engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudKitMapping.zoneID))])
        registered.removeAll()
        if let pending = try? await store.pendingChanges() {
            await register(pending)
        }
    }

    /// La base partagée change : une personne a retiré sa zone, donc tout ce qu'elle partageait avec l'utilisateur disparaît d'ici.
    func handleSharedDatabaseChanges(_ changes: CKSyncEngine.Event.FetchedDatabaseChanges) async {
        for deletion in changes.deletions {
            logger.notice("Une zone partagée a disparu : ses notes quittent cet iPhone")
            try? await store.removeReceived(origin: CloudKitMapping.origin(of: deletion.zoneID))
        }
    }

    /// Les données iCloud ont été effacées hors de cet appareil, ou depuis les réglages d'iCloud. On s'arrête sans rien
    /// effacer de l'iPhone, et rien ne repart vers iCloud tant que l'utilisateur ne rallume pas la synchronisation.
    func stopAfterCloudDeletion(_ source: CloudDataDeletion) async {
        logger.notice("Zone iCloud supprimée : synchronisation arrêtée, données locales conservées")
        // Un dernier message du moteur ne doit pas réécrire l'ancien état après qu'on l'a oublié (D168).
        discardsEngineState = true
        recreatesZone = false
        await stopEngine()
        await forgetServer()
        try? await store.setMeta(MetaKey.isEnabled, Data("0".utf8))
        broadcaster.send(.cloudDataDeleted(source))
    }

    func handleFetched(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges, shared: Bool) async {
        var saves: [SyncRecord] = []
        var snapshots: [ShareSnapshot] = []
        for modification in changes.modifications {
            // L'enregistrement du partage lui-même : qui est dedans, et ce que l'utilisateur peut y faire.
            if let share = modification.record as? CKShare {
                let statuses = share.participants.map { String(describing: $0.acceptanceStatus.rawValue) }.joined(separator: ",")
                logger.notice("Partage reçu du serveur (\(shared ? "base partagée" : "base privée")) : états des personnes [\(statuses, privacy: .public)]")
                snapshots.append(CloudKitMapping.snapshot(from: share))
            } else if let record = CloudKitMapping.syncRecord(from: modification.record, shared: shared) {
                saves.append(record)
            }
        }
        let endedShares = changes.deletions.filter { $0.recordType == CKRecord.SystemType.share }.map(\.recordID.recordName)
        let deletions = changes.deletions.compactMap { CloudKitMapping.key(for: $0.recordID, recordType: $0.recordType) }
        // L'heure du serveur, pour que la corbeille ne suive pas une horloge d'iPhone en avance (D180).
        try? await store.recordServerClock(from: changes.modifications.compactMap { $0.record.modificationDate })
        do {
            let report = try await store.apply(saves: saves, deletions: deletions)
            for snapshot in snapshots { try await store.applyShare(snapshot) }
            for token in endedShares { try await store.removeShare(token: token) }
            if !report.conflictCopies.isEmpty {
                logger.notice("\(report.conflictCopies.count) copie(s) en conflit créée(s)")
            }
            if !report.activities.isEmpty { await notifier.notify(report.activities) }
        } catch {
            logger.error("Changements iCloud non appliqués : \(error.localizedDescription, privacy: .public)")
            // Le moteur les croit reçus et ne les redonnerait jamais : cet iPhone resterait en retard sans le savoir.
            // On oublie où il en est, sans toucher aux versions connues : le prochain démarrage relit toute la zone,
            // et ce qui est déjà là ne change pas.
            discardsEngineState = true
            try? await store.setMeta(MetaKey.engineState, nil)
            try? await store.setMeta(MetaKey.sharedEngineState, nil)
        }
    }

    func handleSent(_ sent: CKSyncEngine.Event.SentRecordZoneChanges, shared: Bool) async {
        let saved = sent.savedRecords.compactMap { CloudKitMapping.syncRecord(from: $0, shared: shared) }
        // Le serveur date chaque élément qu'il garde : c'est son heure à lui (D180).
        try? await store.recordServerClock(from: sent.savedRecords.compactMap(\.modificationDate))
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
            await handleFailedSave(failure.record, error: failure.error, shared: shared)
        }

        // Un élément modifié pendant son envoi reste dans la file, mais le moteur l'a oublié avec l'envoi réussi.
        // On le lui redonne tout de suite, sinon il attendrait la prochaine écriture ou le prochain lancement pour partir.
        if let pending = try? await store.pendingChanges() {
            await register(pending)
        }
    }

    func handleFailedSave(_ record: CKRecord, error: any Error, shared: Bool) async {
        switch CloudKitMapping.classify(error) {
        case .conflict(let server):
            // Quelqu'un a modifié l'élément ailleurs : on fusionne avec la version du serveur, puis on renvoie.
            if let remote = CloudKitMapping.syncRecord(from: server, shared: shared) {
                _ = try? await store.apply(saves: [remote])
                registered.remove(PendingChange(key: remote.key, operation: .save))
            }
            await requeue(record.recordID, shared: shared)
        case .unknownItem:
            if shared {
                // L'élément n'existe plus chez son propriétaire : il ne faut surtout pas le recréer dans sa zone.
                // La suppression arrivera par le moteur, et c'est elle qui retirera la note d'ici.
                logger.notice("Un élément partagé n'existe plus chez son propriétaire")
                if let id = CloudKitMapping.id(of: record.recordID) { try? await store.dropPending(id: id) }
            } else {
                // Le serveur a perdu l'élément : on le renvoie comme neuf.
                if let id = CloudKitMapping.id(of: record.recordID) {
                    try? await store.forgetServerRecord(id: id)
                }
                await requeue(record.recordID, shared: false)
            }
        case .permissionDenied:
            // Le propriétaire a retiré le droit d'écrire pendant que l'utilisateur modifiait hors ligne. La modification ne
            // partira jamais : on la retire de la file, sinon elle serait renvoyée et refusée à chaque lancement.
            // Elle reste sur cet iPhone jusqu'à ce que la version du propriétaire arrive (décision D113).
            logger.notice("Modification refusée : lecture seule")
            if let id = CloudKitMapping.id(of: record.recordID) {
                try? await store.dropPending(id: id)
                registered = registered.filter { $0.key.id != id }
            }
        case .zoneNotFound:
            if shared {
                try? await store.removeReceived(origin: CloudKitMapping.origin(of: record.recordID.zoneID))
            } else {
                await handleMissingZone(for: record.recordID)
            }
        case .zoneDeletedByUser:
            if !shared {
                logger.notice("Arrêt demandé par le serveur : zone supprimée par l'utilisateur (élément \(record.recordType, privacy: .public))")
                await stopAfterCloudDeletion(.iCloudSettings)
            }
        case .quotaExceeded:
            problem = .quotaExceeded
            broadcaster.send(.quotaExceeded)
        case .retry:
            await requeue(record.recordID, shared: shared)
        case .transient:
            noteFailure(error)
        case .other:
            // Le code et le type de l'élément disent d'où vient le refus, ce que la phrase seule ne dit pas (D168).
            let code = (error as? CKError).map { "\($0.code.rawValue)" } ?? "?"
            logger.error(
                "Envoi refusé (code \(code, privacy: .public), élément \(record.recordType, privacy: .public)) : \(error.localizedDescription, privacy: .public)"
            )
            problem = .failed
        }
    }

    /// La zone n'existe pas. Si elle a déjà reçu cet élément, elle a été effacée depuis un autre appareil, et la recréer
    /// annulerait l'effacement voulu par l'utilisateur. Sinon, elle n'a jamais été créée : on la crée, puis on renvoie.
    func handleMissingZone(for recordID: CKRecord.ID) async {
        if let id = CloudKitMapping.id(of: recordID), (try? await store.hasServerRecord(id: id)) == true {
            logger.notice("Arrêt : zone introuvable pour un élément que le serveur avait déjà reçu (\(recordID.recordName, privacy: .public))")
            await stopAfterCloudDeletion(.otherDevice)
            return
        }
        engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudKitMapping.zoneID))])
        await requeue(recordID, shared: false)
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
        } else if [engine, sharedEngine].allSatisfy({
            $0.map { $0.state.pendingRecordZoneChanges.isEmpty && $0.state.pendingDatabaseChanges.isEmpty } ?? true
        }) {
            broadcaster.send(.upToDate(lastSync: .now))
        }
    }
}
