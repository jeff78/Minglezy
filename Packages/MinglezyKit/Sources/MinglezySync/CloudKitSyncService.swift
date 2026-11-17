import CloudKit
import Foundation
import MinglezyCore
import Network
import OSLog

/// Synchronisation avec la base privée CloudKit de l'utilisateur, par `CKSyncEngine`.
///
/// Le moteur ne fait que traduire : tout ce qui touche aux données (quoi envoyer, comment fusionner)
/// est dans `SyncStore`, testé sans réseau. L'app continue de lire et d'écrire en local dans tous les cas.
public actor CloudKitSyncService: SyncControlling, CKSyncEngineDelegate {
    /// Clés de `syncMeta`.
    enum MetaKey {
        static let engineState = "engineState"
        /// L'état du moteur de la base partagée, celle des notes d'autres personnes (décision D113).
        static let sharedEngineState = "sharedEngineState"
        static let isEnabled = "isEnabled"
    }

    /// Nombre d'éléments envoyés à CloudKit en une fois (la limite du service est de 400).
    static let batchSize = 200

    let container: CKContainer
    let store: SyncStore
    /// Prévient de ce que d'autres font dans ce qui est partagé (décision D113).
    let notifier: any ShareNotifying
    nonisolated let broadcaster = SyncStatusBroadcaster(initial: .syncing)
    let logger = Logger(subsystem: "com.minglezy.app", category: "sync")

    var engine: CKSyncEngine?
    /// Le second moteur, sur la base partagée : les notes que d'autres personnes ont partagées avec l'utilisateur.
    var sharedEngine: CKSyncEngine?
    var hasStarted = false
    var pendingObservation: Task<Void, Never>?
    var accountObservation: Task<Void, Never>?
    var pathMonitor: NWPathMonitor?
    var isOnline = true
    /// Les changements déjà confiés au moteur, pour ne pas les lui redonner à chaque écriture.
    var registered: Set<PendingChange> = []
    /// Un problème en cours (stockage plein, réseau absent) à afficher à la place de « à jour ».
    var problem: SyncStatus?
    /// Vrai quand des changements reçus n'ont pas pu être appliqués : l'état du moteur n'est plus enregistré,
    /// pour que le prochain démarrage relise toute la zone au lieu de reprendre après eux.
    var discardsEngineState = false
    /// Vrai de l'allumage à la main jusqu'à ce que la zone soit de nouveau créée sur le serveur : une suppression de la zone
    /// signalée dans cet intervalle date d'avant l'allumage, et l'utilisateur vient justement de demander à la recréer (D168).
    var recreatesZone = false
    /// Les éléments trop gros pour un enregistrement CloudKit, même compressés, gardés sur l'iPhone, avec la version
    /// (`updatedAt` en millisecondes) jugée trop grosse. Une version modifiée est mesurée de nouveau.
    var oversized: [UUID: Int64] = [:]

    public init(
        database: AppDatabase,
        attachments: AttachmentStore,
        reminders: any ReminderScheduling,
        notifier: any ShareNotifying = NoShareNotifier(),
        containerIdentifier: String = "iCloud.com.minglezy.app"
    ) {
        self.notifier = notifier
        self.container = CKContainer(identifier: containerIdentifier)
        self.store = SyncStore(database: database, attachments: attachments, reminders: reminders)
    }

    // MARK: - SyncControlling

    public nonisolated func updates() -> AsyncStream<SyncStatus> {
        broadcaster.updates()
    }

    public func start() async {
        guard !hasStarted else { return }
        hasStarted = true
        watchAccount()
        watchNetwork()
        guard await isEnabled() else {
            broadcaster.send(.disabled)
            return
        }
        await launchEngine()
    }

    public func setEnabled(_ enabled: Bool) async {
        try? await store.setMeta(MetaKey.isEnabled, Data((enabled ? "1" : "0").utf8))
        if enabled {
            logger.notice("Allumage demandé (D168) : le moteur repart de zéro")
            hasStarted = true
            // Allumer à la main repart de zéro : tout ce qui est sur l'iPhone est renvoyé et fusionné avec ce que le compte contient.
            // Sans cela, un moteur relancé avec l'ancien état (jeton d'avant la suppression de la zone) apprenait de nouveau que la
            // zone avait été supprimée, et s'arrêtait aussitôt : l'interrupteur ne restait pas allumé (D168).
            await stopEngine()
            await forgetServer()
            recreatesZone = true
            watchAccount()
            watchNetwork()
            await launchEngine()
        } else {
            await stopEngine()
            // Sans synchronisation, rien ne part ailleurs : la corbeille suit de nouveau l'horloge de l'iPhone (D180).
            try? await store.forgetServerClock()
            broadcaster.send(.disabled)
        }
    }

    public func syncNow() async {
        guard let engine else { return }
        do {
            try await engine.fetchChanges()
            try await engine.sendChanges()
            try await sharedEngine?.fetchChanges()
            try await sharedEngine?.sendChanges()
        } catch {
            logger.error("Échange manuel impossible : \(error.localizedDescription, privacy: .public)")
            noteFailure(error)
        }
    }

    public func deleteCloudData() async -> Bool {
        // Le moteur s'arrête d'abord. Un envoi encore en cours tomberait sur la zone effacée et la ferait recréer,
        // avec toutes les notes dedans, juste après que l'utilisateur a demandé leur effacement.
        await stopEngine()
        do {
            let result = try await container.privateCloudDatabase.modifyRecordZones(
                saving: [],
                deleting: [CloudKitMapping.zoneID]
            )
            if let deletion = result.deleteResults[CloudKitMapping.zoneID], case .failure(let error) = deletion,
                (error as? CKError)?.code != .zoneNotFound
            {
                logger.error("Zone non supprimée : \(error.localizedDescription, privacy: .public)")
                await resumeAfterFailedDeletion()
                return false
            }
        } catch {
            logger.error("Suppression des données iCloud impossible : \(error.localizedDescription, privacy: .public)")
            await resumeAfterFailedDeletion()
            return false
        }
        // Les données restent sur cet iPhone. Tout repartira vers iCloud si l'utilisateur réactive la synchronisation.
        await forgetServer()
        try? await store.setMeta(MetaKey.isEnabled, Data("0".utf8))
        broadcaster.send(.disabled)
        return true
    }

    /// L'effacement n'a pas eu lieu, rien n'a changé : la synchronisation reprend si elle était allumée.
    private func resumeAfterFailedDeletion() async {
        guard await isEnabled() else { return }
        await launchEngine()
    }

    // MARK: - Démarrage et arrêt

    func isEnabled() async -> Bool {
        // Tant que l'utilisateur n'a pas allumé l'interrupteur, rien ne part vers iCloud (D108).
        guard let data = try? await store.meta(MetaKey.isEnabled) else { return false }
        return String(bytes: data, encoding: .utf8) == "1"
    }

    /// Crée le moteur si un compte iCloud est connecté. Sinon l'app reste en local et affiche pourquoi.
    func launchEngine() async {
        await stopEngine()
        let account: CKAccountStatus
        do {
            account = try await container.accountStatus()
        } catch {
            logger.error("Statut du compte iCloud illisible : \(error.localizedDescription, privacy: .public)")
            broadcaster.send(.failed)
            return
        }
        switch account {
        case .available:
            break
        case .noAccount:
            broadcaster.send(.noAccount)
            return
        case .restricted:
            broadcaster.send(.restricted)
            return
        case .couldNotDetermine, .temporarilyUnavailable:
            broadcaster.send(.failed)
            return
        @unknown default:
            broadcaster.send(.failed)
            return
        }

        let saved = (try? await store.meta(MetaKey.engineState)).flatMap {
            try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0)
        }
        var configuration = CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: saved,
            delegate: self
        )
        configuration.automaticallySync = true
        let engine = CKSyncEngine(configuration)
        self.engine = engine
        // Le nouveau moteur part de l'état qu'on vient de lire : le sien peut de nouveau être enregistré.
        discardsEngineState = false
        problem = nil
        logger.notice("Moteur lancé (état enregistré : \(saved == nil ? "aucun" : "ancien", privacy: .public))")
        broadcaster.send(isOnline ? .syncing : .offline)

        if saved == nil {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudKitMapping.zoneID))])
        }

        let savedShared = (try? await store.meta(MetaKey.sharedEngineState)).flatMap {
            try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0)
        }
        // Sans collaboration (V1, D151), personne ne partage avec l'utilisateur : le moteur de la base partagée n'est pas lancé.
        if Collaboration.isEnabled {
            var sharedConfiguration = CKSyncEngine.Configuration(
                database: container.sharedCloudDatabase,
                stateSerialization: savedShared,
                delegate: self
            )
            sharedConfiguration.automaticallySync = true
            sharedEngine = CKSyncEngine(sharedConfiguration)
        }
        observePendingChanges()
    }

    func stopEngine() async {
        pendingObservation?.cancel()
        pendingObservation = nil
        registered.removeAll()
        oversized.removeAll()
        if let engine {
            await engine.cancelOperations()
        }
        if let sharedEngine {
            await sharedEngine.cancelOperations()
        }
        engine = nil
        sharedEngine = nil
    }

    /// Oublie tout ce qu'on sait du serveur et remet tout dans la file : au prochain démarrage du moteur,
    /// tout est envoyé et fusionné avec ce que contient le compte.
    func forgetServer() async {
        try? await store.setMeta(MetaKey.engineState, nil)
        try? await store.setMeta(MetaKey.sharedEngineState, nil)
        // L'heure du serveur sera relue au prochain échange (D180).
        try? await store.forgetServerClock()
        try? await store.forgetServerState()
        try? await store.markEverythingPending()
    }

    // MARK: - Compte et réseau

    func watchAccount() {
        guard accountObservation == nil else { return }
        accountObservation = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .CKAccountChanged) {
                guard let self else { return }
                await self.accountDidChange()
            }
        }
    }

    func accountDidChange() async {
        guard await isEnabled() else { return }
        await launchEngine()
    }

    func watchNetwork() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        pathMonitor = monitor
        let updates = AsyncStream<Bool> { continuation in
            monitor.pathUpdateHandler = { continuation.yield($0.status == .satisfied) }
            monitor.start(queue: DispatchQueue(label: "com.minglezy.sync.network"))
        }
        Task { [weak self] in
            for await online in updates {
                await self?.networkDidChange(online: online)
            }
        }
    }

    func networkDidChange(online: Bool) {
        isOnline = online
        guard engine != nil else { return }
        if !online {
            broadcaster.send(.offline)
        } else if broadcaster.current == .offline {
            problem = nil
            broadcaster.send(.syncing)
        }
    }

    // MARK: - File d'envoi

    /// Confie au moteur chaque changement local, dès qu'il apparaît dans la file.
    func observePendingChanges() {
        pendingObservation?.cancel()
        pendingObservation = Task { [weak self, store] in
            do {
                for try await changes in store.observePendingChanges() {
                    guard let self else { return }
                    // Une note reçue qui n'a changé que de rangement ou de favori n'a rien à envoyer (décision D113).
                    try? await store.dropUnchangedReceivedSaves()
                    let current = (try? await store.pendingChanges()) ?? changes
                    await self.register(current)
                }
            } catch {
                self?.logger.error("Suivi de la file d'envoi arrêté : \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    func register(_ changes: [PendingChange]) async {
        guard let engine else { return }
        let current = Set(changes)
        // Un élément trop gros qui a été supprimé depuis n'a plus à être signalé.
        let saves = Set(current.filter { $0.operation == .save }.map(\.key.id))
        oversized = oversized.filter { saves.contains($0.key) }
        // Un élément qui a changé de nature (envoi puis suppression) ne doit plus être envoyé.
        let outdated = registered.subtracting(current)
        registered.formIntersection(current)

        let fresh = current.subtracting(registered)
        guard !fresh.isEmpty || !outdated.isEmpty else { return }
        registered.formUnion(fresh)

        // Un élément envoyé puis supprimé avant l'envoi : seule la suppression compte.
        let replacedSaves = outdated.filter { $0.operation == .save && current.contains(PendingChange(key: $0.key, operation: .delete)) }
        if !replacedSaves.isEmpty {
            let origins = (try? await store.origins(of: replacedSaves.map(\.key))) ?? [:]
            let removals = replacedSaves.map { Self.pendingChange(for: $0, origin: origins[$0.key.id]) }
            engine.state.remove(pendingRecordZoneChanges: removals)
            sharedEngine?.state.remove(pendingRecordZoneChanges: removals)
        }
        // Ce qui vient de la zone d'une autre personne part par le moteur de la base partagée, jamais par l'autre.
        let origins = (try? await store.origins(of: fresh.map(\.key))) ?? [:]
        let own = fresh.filter { origins[$0.key.id] == nil }
        let received = fresh.subtracting(own)
        engine.state.add(pendingRecordZoneChanges: own.map { Self.pendingChange(for: $0, origin: nil) })
        sharedEngine?.state.add(pendingRecordZoneChanges: received.map { Self.pendingChange(for: $0, origin: origins[$0.key.id]) })
    }

    static func pendingChange(for change: PendingChange, origin: String?) -> CKSyncEngine.PendingRecordZoneChange {
        let recordID = CloudKitMapping.recordID(for: change.key, origin: origin)
        return change.operation == .save ? .saveRecord(recordID) : .deleteRecord(recordID)
    }

    /// Remet un changement dans la file du moteur, par exemple après un conflit fusionné.
    func requeue(_ recordID: CKRecord.ID, shared: Bool) async {
        guard let engine = shared ? sharedEngine : engine, let id = CloudKitMapping.id(of: recordID) else { return }
        guard let pending = try? await store.pendingChanges().first(where: { $0.key.id == id }) else { return }
        registered.insert(pending)
        let origin = shared ? CloudKitMapping.origin(of: recordID.zoneID) : nil
        engine.state.add(pendingRecordZoneChanges: [Self.pendingChange(for: pending, origin: origin)])
    }
}
