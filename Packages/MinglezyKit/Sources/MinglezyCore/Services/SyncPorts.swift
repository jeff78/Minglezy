import Foundation
import Synchronization

/// Où en est la synchronisation iCloud, vu depuis les réglages.
public enum SyncStatus: Sendable, Equatable {
    /// Cette version de l'app n'a pas de synchronisation (aperçus, tests).
    case unavailable
    /// L'utilisateur a coupé la synchronisation.
    case disabled
    /// Les données iCloud ont été supprimées ailleurs que dans les réglages de Minglezy sur cet iPhone :
    /// la synchronisation s'est arrêtée.
    case cloudDataDeleted(CloudDataDeletion)
    /// Aucun compte iCloud n'est connecté à cet iPhone.
    case noAccount
    /// iCloud est limité sur cet iPhone (contrôle parental, profil de gestion).
    case restricted
    /// Pas de réseau : les modifications partiront au retour de la connexion.
    case offline
    /// Le stockage iCloud est plein.
    case quotaExceeded
    /// Une note ou une tâche dépasse la taille d'un enregistrement iCloud, même compressée : elle reste sur l'iPhone.
    case itemTooLarge
    case syncing
    case upToDate(lastSync: Date?)
    case failed
}

/// D'où vient l'effacement des données iCloud, pour le dire exactement à l'utilisateur.
public enum CloudDataDeletion: Sendable, Equatable {
    /// « Supprimer mes données iCloud » dans Minglezy, sur un autre appareil.
    case otherDevice
    /// La gestion du stockage des réglages d'iCloud, sur cet iPhone ou ailleurs.
    case iCloudSettings
}

/// Ce que l'app demande à la synchronisation. Le moteur CloudKit vit dans `MinglezySync`,
/// les écrans ne connaissent que ce protocole.
public protocol SyncControlling: Sendable {
    /// Démarre la synchronisation si elle est activée. Sans effet si elle tourne déjà.
    func start() async

    /// L'état actuel, puis chacun des suivants.
    func updates() -> AsyncStream<SyncStatus>

    func setEnabled(_ enabled: Bool) async

    /// Demande un échange immédiat avec iCloud.
    func syncNow() async

    /// Efface la zone CloudKit de l'utilisateur et arrête la synchronisation.
    /// Les données restent sur cet iPhone. Renvoie `false` si l'effacement n'a pas pu avoir lieu, par exemple sans réseau.
    func deleteCloudData() async -> Bool
}

/// Synchronisation absente, pour les aperçus et les tests.
public struct NoSync: SyncControlling {
    public init() {}
    public func start() async {}
    public func updates() -> AsyncStream<SyncStatus> {
        AsyncStream { continuation in
            continuation.yield(.unavailable)
            continuation.finish()
        }
    }
    public func setEnabled(_ enabled: Bool) async {}
    public func syncNow() async {}
    public func deleteCloudData() async -> Bool { false }
}

/// Garde une valeur courante et la diffuse à tous ceux qui l'écoutent.
public final class ValueBroadcaster<Value: Sendable & Equatable>: Sendable {
    private struct State {
        var value: Value
        var listeners: [UUID: AsyncStream<Value>.Continuation] = [:]
    }

    private let state: Mutex<State>

    public init(initial: Value) {
        state = Mutex(State(value: initial))
    }

    public var current: Value {
        state.withLock { $0.value }
    }

    public func send(_ value: Value) {
        let listeners = state.withLock { state -> [AsyncStream<Value>.Continuation] in
            guard state.value != value else { return [] }
            state.value = value
            return Array(state.listeners.values)
        }
        for listener in listeners {
            listener.yield(value)
        }
    }

    /// La valeur actuelle tout de suite, puis chaque changement.
    public func updates() -> AsyncStream<Value> {
        AsyncStream { continuation in
            let id = UUID()
            let initial = state.withLock { state -> Value in
                state.listeners[id] = continuation
                return state.value
            }
            continuation.yield(initial)
            continuation.onTermination = { [weak self] _ in
                self?.state.withLock { _ = $0.listeners.removeValue(forKey: id) }
            }
        }
    }
}

/// L'état de la synchronisation, diffusé aux réglages.
public typealias SyncStatusBroadcaster = ValueBroadcaster<SyncStatus>
