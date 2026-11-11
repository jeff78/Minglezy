import MinglezyCore
import StoreKit
import Synchronization

/// Les abonnements Minglezy Plus. Les identifiants sont ceux du fichier `StoreKit/Minglezy.storekit` et doivent
/// être créés à l'identique dans App Store Connect.
public enum PlusProducts {
    public static let monthly = "com.minglezy.plus.monthly"
    public static let yearly = "com.minglezy.plus.yearly"
    public static let all: Set<String> = [monthly, yearly]
    // Pas d'identifiant de groupe écrit ici : App Store Connect attribue le sien, différent de celui du fichier `.storekit`.
    // L'écran d'abonnement et l'état passent par les produits eux-mêmes (D147).
}

/// Dit si Minglezy Plus est actif. C'est la seule source de vérité : le reste de l'app l'interroge,
/// jamais StoreKit directement (brief, section 12).
///
/// Les droits sont vérifiés sur l'appareil avec `Transaction.currentEntitlements`, sans serveur, et suivent
/// `Transaction.updates` (renouvellement, expiration, remboursement, achat sur un autre appareil).
public final class EntitlementService: EntitlementProviding {
    private let broadcaster = ValueBroadcaster<Bool>(initial: false)
    private let listener = Mutex<Task<Void, Never>?>(nil)

    public init() {
        start()
    }

    deinit {
        listener.withLock { $0?.cancel() }
    }

    /// Écoute les transactions. Démarré à la création, sans effet s'il l'est déjà.
    public func start() {
        listener.withLock { task in
            guard task == nil else { return }
            // Les transactions sont écoutées tout de suite, sans attendre la première lecture des droits qui passe par le réseau.
            Task { [weak self] in await self?.refresh() }
            task = Task { [weak self] in
                for await update in Transaction.updates {
                    if case .verified(let transaction) = update {
                        await transaction.finish()
                    }
                    await self?.refresh()
                }
            }
        }
    }

    public func isPlusActive() async -> Bool {
        await refresh()
    }

    public func updates() -> AsyncStream<Bool> {
        broadcaster.updates()
    }

    /// Redemande à l'App Store les achats de l'utilisateur, puis relit les droits.
    public func restorePurchases() async throws {
        try await AppStore.sync()
        await refresh()
    }

    /// Relit les droits actifs et les diffuse.
    @discardableResult
    func refresh() async -> Bool {
        let active = await hasActiveSubscription()
        broadcaster.send(active)
        return active
    }

    /// L'état du groupe d'abonnement, tel que le voit l'App Store : abonné ou en période de grâce de facturation
    /// donnent accès, expiré ou remboursé non. Si l'état ne peut pas être lu, par exemple sans réseau, ou si l'App Store
    /// ne rend pas les produits, on se rabat
    /// sur les transactions déjà vérifiées et gardées sur l'appareil. Sans ce repli, une liste vide refusait Plus
    /// à un abonné qui a bien payé.
    private func hasActiveSubscription() async -> Bool {
        let products = (try? await Product.products(for: PlusProducts.all)) ?? []
        let subscription = products.lazy.compactMap(\.subscription).first
        if let subscription, let statuses = try? await subscription.status, !statuses.isEmpty {
            return statuses.contains { status in
                guard case .verified(let transaction) = status.transaction, PlusProducts.all.contains(transaction.productID) else {
                    return false
                }
                return status.state == .subscribed || status.state == .inGracePeriod
            }
        }
        return await hasVerifiedEntitlement()
    }

    /// Une transaction compte si elle est vérifiée par Apple, concerne Minglezy Plus, n'est pas remboursée et n'a pas expiré.
    private func hasVerifiedEntitlement() async -> Bool {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, PlusProducts.all.contains(transaction.productID) else { continue }
            // `currentEntitlements` ne rend que les abonnements actifs, période de grâce comprise : la date d'expiration n'est pas
            // relue ici, sinon un abonné en période de grâce et hors ligne perdrait Plus (D44).
            if transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }
}
