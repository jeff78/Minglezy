import MinglezyCore
import MinglezyStore
import Observation
import SwiftUI

/// La porte d'une fonction Plus, pour un écran (décision D127). Elle demande les droits **au moment du geste**, pas avant :
/// un abonné qui touche le bouton aussitôt après le lancement ne voit jamais l'écran d'abonnement par erreur.
///
/// Un écran a sa porte (`@State private var plusGate = PlusGate()`) et y accroche `.plusGated(by:services:)`.
@MainActor
@Observable
final class PlusGate {
    /// Vrai quand l'écran d'abonnement est montré.
    var showsPaywall = false
    /// L'état de l'abonnement, suivi par `observe`. Sert aux écrans qui doivent décider sans attendre (la recherche).
    private(set) var isActive = false

    /// Ce que l'utilisateur voulait faire quand l'écran d'abonnement est apparu : on le fait s'il s'abonne.
    private var pending: (@MainActor () -> Void)?
    private var didSubscribe = false

    /// Vrai si la fonction est ouverte d'après le dernier état connu. Pour décider d'un affichage, pas pour protéger une action.
    func allows(_ feature: PlusFeature) -> Bool {
        !PlusFeature.enforced.contains(feature) || isActive
    }

    func observe(_ entitlements: any EntitlementProviding) async {
        for await active in entitlements.updates() {
            isActive = active
        }
    }

    /// Fait `action` si la fonction est ouverte, sinon montre l'écran d'abonnement. Après un abonnement réussi, `action` est faite
    /// à la fermeture de l'écran : l'utilisateur ne retouche pas le bouton.
    func perform(_ feature: PlusFeature, entitlements: any EntitlementProviding, _ action: @escaping @MainActor () -> Void) {
        Task {
            if await entitlements.canUse(feature) {
                action()
            } else {
                present(replaying: action)
            }
        }
    }

    /// Montre l'écran d'abonnement. `action` est faite si l'utilisateur s'abonne.
    func present(replaying action: (@MainActor () -> Void)? = nil) {
        pending = action
        didSubscribe = false
        showsPaywall = true
    }

    fileprivate func subscribed(_ entitlements: any EntitlementProviding) async {
        // Un achat réussi : on relit les droits pour que les fonctions Plus s'ouvrent aussitôt.
        isActive = await entitlements.isPlusActive()
        didSubscribe = isActive
    }

    fileprivate func paywallDismissed() {
        defer {
            pending = nil
            didSubscribe = false
        }
        guard didSubscribe else { return }
        pending?()
    }
}

extension View {
    /// Accroche une porte Plus à l'écran : elle suit l'abonnement et montre l'écran d'abonnement quand on le lui demande.
    func plusGated(by gate: PlusGate, services: AppServices) -> some View {
        sheet(
            isPresented: Binding(get: { gate.showsPaywall }, set: { gate.showsPaywall = $0 }),
            onDismiss: { gate.paywallDismissed() },
            content: {
                PlusSubscriptionView { await gate.subscribed(services.entitlements) }
            }
        )
        .task { await gate.observe(services.entitlements) }
    }
}

extension PlusGate {
    /// Le libellé d'une action Plus dans un menu : son nom, et « Avec Minglezy Plus » en sous-titre tant qu'on n'est pas
    /// abonné. Toutes les actions réservées le disent de la même façon, avant qu'on les touche (D138).
    func menuLabel(_ title: Text, symbol: String, for feature: PlusFeature) -> some View {
        Label {
            title
            if !allows(feature) {
                Text("Avec Minglezy Plus", bundle: .module)
            }
        } icon: {
            Image(systemName: symbol)
        }
    }
}
