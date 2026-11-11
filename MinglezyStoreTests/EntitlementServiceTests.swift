import Foundation
import MinglezyCore
import MinglezyStore
import StoreKit
import StoreKitTest
import Testing

private final class BundleToken {}

/// Les achats se font dans une session StoreKit de test, avec le fichier `StoreKit/Minglezy.storekit` :
/// sans compte sandbox, sans réseau, et sans rien acheter pour de vrai.
///
/// Chaque test a sa propre instance : `init` prépare une session vierge et `deinit` la vide, pour ne laisser aucun
/// abonnement dans l'état StoreKit du simulateur, que les tests d'interface verraient ensuite comme un vrai.
@Suite("Abonnement Minglezy Plus", .serialized)
final class EntitlementServiceTests {
    private let session: SKTestSession

    init() throws {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "Minglezy", withExtension: "storekit"))
        session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.askToBuyEnabled = false
    }

    deinit {
        session.clearTransactions()
        session.resetToDefaultState()
    }

    /// StoreKit de test met à jour ses droits de façon asynchrone : on attend un court instant l'état voulu.
    private func becomes(_ expected: Bool, in service: EntitlementService) async -> Bool {
        for _ in 0..<150 {
            if await service.isPlusActive() == expected { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    @Test("Les deux formules existent, aux prix du brief, avec sept jours d'essai sur l'annuelle")
    func products() async throws {
        let products = try await Product.products(for: PlusProducts.all)
        #expect(Set(products.map(\.id)) == PlusProducts.all)

        let monthly = try #require(products.first { $0.id == PlusProducts.monthly })
        let yearly = try #require(products.first { $0.id == PlusProducts.yearly })
        // Le prix affiché est celui que voit l'utilisateur. (`price` ressort tronqué dans la session de test en locale française.)
        #expect(monthly.displayPrice.contains("2,99"), "mensuel : \(monthly.displayPrice)")
        #expect(yearly.displayPrice.contains("24,99"), "annuel : \(yearly.displayPrice)")
        #expect(monthly.subscription?.subscriptionPeriod.unit == .month && monthly.subscription?.subscriptionPeriod.value == 1)
        #expect(yearly.subscription?.subscriptionPeriod.unit == .year && yearly.subscription?.subscriptionPeriod.value == 1)

        let trial = try #require(yearly.subscription?.introductoryOffer)
        #expect(trial.paymentMode == .freeTrial)
        #expect(trial.period.unit == .week && trial.period.value == 1)
        #expect(monthly.subscription?.introductoryOffer == nil)
        // Les deux formules sont dans le même groupe : on ne peut être abonné qu'à l'une des deux.
        #expect(monthly.subscription?.subscriptionGroupID == yearly.subscription?.subscriptionGroupID)
    }

    @Test("Sans achat, Minglezy Plus n'est pas actif")
    func notSubscribedByDefault() async {
        let service = EntitlementService()
        #expect(await service.isPlusActive() == false)
    }

    @Test("Acheter l'abonnement annuel active Plus, et l'état est diffusé")
    func yearlyPurchase() async throws {
        let service = EntitlementService()
        var states = service.updates().makeAsyncIterator()
        #expect(await states.next() == false)

        try await session.buyProduct(productIdentifier: PlusProducts.yearly)

        #expect(await service.isPlusActive() == true)
        #expect(await states.next() == true)
    }

    @Test("L'abonnement mensuel active aussi Plus")
    func monthlyPurchase() async throws {
        let service = EntitlementService()
        try await session.buyProduct(productIdentifier: PlusProducts.monthly)
        #expect(await service.isPlusActive() == true)
    }

    @Test("Un abonnement expiré ne donne plus accès aux fonctions Plus")
    func expiration() async throws {
        let service = EntitlementService()
        try await session.buyProduct(productIdentifier: PlusProducts.monthly)
        #expect(await service.isPlusActive() == true)

        try session.expireSubscription(productIdentifier: PlusProducts.monthly)

        #expect(await becomes(false, in: service), "L'accès doit se retirer à l'expiration")
    }

    @Test("Un achat remboursé retire l'accès")
    func refund() async throws {
        let service = EntitlementService()
        try await session.buyProduct(productIdentifier: PlusProducts.yearly)
        let transaction = try #require(session.allTransactions().first)
        #expect(await service.isPlusActive() == true)

        try await session.refundTransaction(identifier: transaction.identifier)

        #expect(await becomes(false, in: service), "L'accès doit se retirer au remboursement")
    }

    @Test("Restaurer les achats retrouve un abonnement acheté ailleurs")
    func restore() async throws {
        try await session.buyProduct(productIdentifier: PlusProducts.yearly)
        // Un « nouvel appareil » : un service tout neuf, qui ne connaît encore rien.
        let service = EntitlementService()
        try await service.restorePurchases()
        #expect(await service.isPlusActive() == true)
    }
}
