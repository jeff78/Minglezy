import MinglezyCore
import StoreKit
import SwiftUI

/// Les conditions d'utilisation, exigées sur l'écran d'abonnement (règle 3.1.2 de l'App Store) : le contrat de licence
/// standard d'Apple, utilisable tel quel. La politique de confidentialité, elle, s'affiche dans l'app (`PrivacyPolicyView`),
/// pour ne dépendre d'aucun domaine qui ne serait pas à nous.
public enum PlusLinks {
    public static let termsOfService = link("https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")

    private static func link(_ address: String) -> URL {
        URL(string: address) ?? URL(fileURLWithPath: "/")
    }
}

/// L'écran d'abonnement. Il n'apparaît que lorsque l'utilisateur touche une fonction Plus, ou depuis les réglages :
/// jamais avant la première note. Prix, durée et essai gratuit viennent de l'App Store, avec le bouton
/// « Restaurer les achats » et les liens vers les conditions et la confidentialité.
public struct PlusSubscriptionView: View {
    private let showsAI: Bool
    private let onCompletion: @Sendable () async -> Void
    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - showsAI: met l'IA en avant seulement sur un iPhone compatible Apple Intelligence.
    ///   - onCompletion: appelé après un achat réussi, pour relire les droits.
    public init(showsAI: Bool, onCompletion: @escaping @Sendable () async -> Void = {}) {
        self.showsAI = showsAI
        self.onCompletion = onCompletion
    }

    public var body: some View {
        NavigationStack {
            SubscriptionStoreView(groupID: PlusProducts.groupID) {
                marketing
            }
            .subscriptionStoreControlStyle(.prominentPicker)
            .subscriptionStoreButtonLabel(.multiline)
            .storeButton(.visible, for: .restorePurchases)
            .subscriptionStorePolicyDestination(url: PlusLinks.termsOfService, for: .termsOfService)
            .subscriptionStorePolicyDestination(for: .privacyPolicy) {
                PrivacyPolicyView()
            }
            .onInAppPurchaseCompletion { _, result in
                if case .success(.success) = result {
                    await onCompletion()
                    dismiss()
                }
            }
        }
        .accessibilityIdentifier("plus.sheet")
    }

    private var marketing: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Minglezy Plus", bundle: .module)
                .font(.largeTitle.bold())
            VStack(alignment: .leading, spacing: 12) {
                if showsAI {
                    feature("wand.and.stars") {
                        Text("Extrais les tâches d'une note avec l'IA de ton iPhone.", bundle: .module)
                    }
                }
                feature("doc.viewfinder") {
                    Text("Scanne un document et ajoute-le à une note.", bundle: .module)
                }
            }
            Text(
                """
                Tout le reste reste gratuit pour toujours, tes notes, tes tâches, la synchronisation iCloud et \
                l'export. Si ton abonnement s'arrête, tu gardes tout ce que tu as créé.
                """,
                bundle: .module
            )
            .font(.footnote)
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary.opacity(0.72))
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    private func feature(_ symbol: String, @ViewBuilder text: () -> Text) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)
            text().font(.subheadline)
        }
    }
}

/// Un bouton qui ouvre la gestion de l'abonnement de l'App Store (changer de formule, résilier).
public struct ManageSubscriptionButton<Label: View>: View {
    private let label: Label
    @State private var isPresented = false

    public init(@ViewBuilder label: () -> Label) {
        self.label = label()
    }

    public var body: some View {
        Button {
            isPresented = true
        } label: {
            label
        }
        .manageSubscriptionsSheet(isPresented: $isPresented, subscriptionGroupID: PlusProducts.groupID)
    }
}
