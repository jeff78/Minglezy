import Foundation

/// Les fonctions réservées à Minglezy Plus (brief, section 12). Tout le reste de l'app est gratuit et sans limite.
public enum PlusFeature: String, Sendable, CaseIterable {
    /// Repérer les tâches d'une note avec l'IA de l'iPhone.
    case taskExtraction
    /// Scanner un document avec l'appareil photo et l'ajouter à une note.
    case documentScan
}

/// La seule source de vérité sur Minglezy Plus. Les fonctionnalités l'interrogent, jamais StoreKit directement,
/// pour pouvoir réserver une fonction à Plus sans refonte et tester sans achat.
public protocol EntitlementProviding: Sendable {
    /// Vrai si un abonnement Minglezy Plus est actif en ce moment.
    func isPlusActive() async -> Bool

    /// L'état actuel, puis chaque changement (achat, renouvellement, expiration, remboursement).
    func updates() -> AsyncStream<Bool>

    /// Redemande à l'App Store les achats de l'utilisateur (exigence 3.1.2 de l'App Store).
    func restorePurchases() async throws
}

/// Sans abonnement. Valeur par défaut des aperçus et des tests.
public struct NoEntitlements: EntitlementProviding {
    public init() {}
    public func isPlusActive() async -> Bool { false }
    public func updates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            continuation.yield(false)
            continuation.finish()
        }
    }
    public func restorePurchases() async throws {}
}

/// Un état Plus fixé à la main, pour les tests et les parcours d'interface (`-fake-plus`).
public final class ManualEntitlements: EntitlementProviding {
    private let broadcaster: ValueBroadcaster<Bool>

    public init(active: Bool) {
        broadcaster = ValueBroadcaster(initial: active)
    }

    public func set(_ active: Bool) {
        broadcaster.send(active)
    }

    public func isPlusActive() async -> Bool { broadcaster.current }
    public func updates() -> AsyncStream<Bool> { broadcaster.updates() }
    public func restorePurchases() async throws {}
}
