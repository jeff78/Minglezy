import MinglezyCore
import StoreKit
import Synchronization

/// Les abonnements Minglezy Plus. Les identifiants sont ceux du fichier `StoreKit/Minglezy.storekit` et doivent
/// être créés à l'identique dans App Store Connect.
public enum PlusProducts {
    public static let monthly = "com.minglezy.plus.monthly"
    public static let yearly = "com.minglezy.plus.yearly"
    public static let all: Set<String> = [monthly, yearly]
    /// Le groupe d'abonnement. Les deux formules en font partie : on ne peut être abonné qu'à l'une des deux.
    public static let groupID = "21482910"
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
            task = Task { [weak self] in
                await self?.refresh()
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
    /// ne connaît pas ce groupe (identifiant pas encore remplacé par celui d'App Store Connect, décision D43), on se rabat
    /// sur les transactions déjà vérifiées et gardées sur l'appareil. Sans ce repli, une liste vide refusait Plus
    /// à un abonné qui a bien payé.
    private func hasActiveSubscription() async -> Bool {
        if let statuses = try? await Product.SubscriptionInfo.status(for: PlusProducts.groupID), !statuses.isEmpty {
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
            let isExpired = transaction.expirationDate.map { $0 <= .now } ?? false
            if transaction.revocationDate == nil, !isExpired {
                return true
            }
        }
        return false
    }
}
