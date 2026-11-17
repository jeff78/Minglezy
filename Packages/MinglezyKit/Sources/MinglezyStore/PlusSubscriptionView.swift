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
/// jamais avant la première note. Prix et durée viennent de l'App Store (pas d'essai gratuit, D171), avec le bouton
/// « Restaurer les achats » et les liens vers les conditions et la confidentialité.
public struct PlusSubscriptionView: View {
    private let onCompletion: @Sendable () async -> Void
    @Environment(\.dismiss) private var dismiss

    /// - Parameter onCompletion: appelé après un achat réussi, pour relire les droits.
    public init(onCompletion: @escaping @Sendable () async -> Void = {}) {
        self.onCompletion = onCompletion
    }

    public var body: some View {
        NavigationStack {
            SubscriptionStoreView(productIDs: PlusProducts.all) {
                marketing.environment(\.locale, appLocale)
            }
            .subscriptionStoreControlStyle(.prominentPicker)
            .subscriptionStoreButtonLabel(.multiline)
            .storeButton(.visible, for: .restorePurchases)
            .subscriptionStorePolicyDestination(url: PlusLinks.termsOfService, for: .termsOfService)
            .subscriptionStorePolicyDestination(for: .privacyPolicy) {
                PrivacyPolicyView()
            }
            .onInAppPurchaseCompletion { _, result in
                if case .success(.success(let verification)) = result {
                    // L'achat est terminé ici, sinon il reviendrait au lancement suivant par `Transaction.updates`.
                    if case .verified(let transaction) = verification { await transaction.finish() }
                    await onCompletion()
                    dismiss()
                }
            }
        }
        .accessibilityIdentifier("plus.sheet")
    }

    /// La langue de l'app. `SubscriptionStoreView` donne à son contenu la langue de la boutique, et non celle de l'app :
    /// sans ce réglage, un iPhone en anglais avec un compte français montrait ces textes en français (D176).
    private var appLocale: Locale {
        Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")
    }

    private var marketing: some View {
        VStack(spacing: 16) {
            // Pas d'étincelles : sur iOS, elles annoncent Apple Intelligence, et Plus n'est pas une fonction d'IA (D138).
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 44))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Minglezy Plus", bundle: .module)
                .font(.largeTitle.bold())
            Text(
                """
                Minglezy Plus ajoute des fonctions avancées. Tes notes, tes tâches, la synchronisation iCloud et l'export \
                restent gratuits, pour toujours.
                """,
                bundle: .module
            )
            .font(.footnote)
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary.opacity(0.72))
            VStack(alignment: .leading, spacing: 14) {
                // Seules les fonctions vraiment réservées sont montrées : on ne vend pas ce qui est encore gratuit.
                ForEach(PlusFeature.allCases.filter(PlusFeature.enforced.contains), id: \.self) { feature in
                    FeatureRow(feature: feature)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("plus.features")
            Text(endOfSubscriptionPromise, bundle: .module)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary.opacity(0.72))
                .accessibilityIdentifier("plus.promise")
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    /// Ce qui reste quand l'abonnement s'arrête (brief, section 12) : rien de ce que l'utilisateur a créé ne disparaît.
    private var endOfSubscriptionPromise: LocalizedStringKey {
        if PlusFeature.enforced.contains(.collaboration) {
            """
            Si ton abonnement s'arrête, rien ne disparaît. Tes notes verrouillées s'ouvrent toujours avec ton mot de passe. \
            Tes dossiers et tes listes intelligents, tes calculs, tes graphiques et tes transcriptions restent là. \
            Tes rappels sonnent encore et tes partages continuent.
            """
        } else {
            """
            Si ton abonnement s'arrête, rien ne disparaît. Tes notes verrouillées s'ouvrent toujours avec ton mot de passe. \
            Tes dossiers et tes listes intelligents, tes calculs, tes graphiques et tes transcriptions restent là. \
            Tes rappels sonnent encore.
            """
        }
    }
}

/// Une fonction de Plus : un pictogramme, ce qu'elle fait en quelques mots et une phrase pour la comprendre.
private struct FeatureRow: View {
    let feature: PlusFeature
    /// La place du pictogramme grandit avec le texte : à 30 points fixes, « f(x) » touchait son titre en très grand texte (D180).
    @ScaledMetric(relativeTo: .title3) private var symbolWidth: CGFloat = 30

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: symbolWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title.font(.subheadline.weight(.semibold))
                detail
                    .font(.footnote)
                    .foregroundStyle(.primary.opacity(0.72))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plus.feature.\(feature.rawValue)")
    }

    private var symbol: String {
        switch feature {
        case .collaboration: "person.2"
        case .noteLock: "lock"
        case .smartFolders: "folder.badge.gearshape"
        case .attachmentTextSearch: "text.viewfinder"
        case .extraReminders: "bell.badge"
        case .smartTaskFilters: "line.3.horizontal.decrease.circle"
        case .timeBlocks: "clock"
        case .customRecurrence: "repeat"
        case .calculations: "function"
        case .graphs: "chart.xyaxis.line"
        case .transcription: "waveform"
        case .noteVersions: "clock.arrow.circlepath"
        }
    }

    private var title: Text {
        switch feature {
        case .collaboration: Text("Partage et écris à plusieurs", bundle: .module)
        case .noteLock: Text("Verrouille tes notes", bundle: .module)
        case .smartFolders: Text("Dossiers intelligents", bundle: .module)
        case .attachmentTextSearch: Text("Cherche dans tes images et tes PDF", bundle: .module)
        case .extraReminders: Text("Plusieurs rappels par tâche", bundle: .module)
        case .smartTaskFilters: Text("Listes de tâches intelligentes", bundle: .module)
        case .timeBlocks: Text("Blocs de temps", bundle: .module)
        case .customRecurrence: Text("Répétitions personnalisées", bundle: .module)
        case .calculations: Text("Calcule dans tes notes", bundle: .module)
        case .graphs: Text("Graphiques", bundle: .module)
        case .transcription: Text("Transcris tes enregistrements", bundle: .module)
        case .noteVersions: Text("Historique des notes partagées", bundle: .module)
        }
    }

    private var detail: Text {
        switch feature {
        case .collaboration:
            Text("Invite des personnes à lire ou à modifier une note ou un dossier. Elles n'ont pas besoin de Plus.", bundle: .module)
        case .noteLock:
            Text("Protège une note avec un mot de passe, Face ID ou Touch ID.", bundle: .module)
        case .smartFolders:
            Text("Un dossier qui se remplit tout seul selon les critères que tu choisis.", bundle: .module)
        case .attachmentTextSearch:
            Text("Retrouve une note grâce au texte d'une photo, d'un scan ou d'un PDF.", bundle: .module)
        case .extraReminders:
            Text("Pose jusqu'à cinq rappels sur une tâche, pour ne plus rien oublier.", bundle: .module)
        case .smartTaskFilters:
            Text("Une liste qui se remplit toute seule selon la priorité, le dossier ou l'échéance.", bundle: .module)
        case .timeBlocks:
            Text("Donne une heure et une durée à une tâche, et reçois un rappel avant qu'elle commence.", bundle: .module)
        case .customRecurrence:
            Text("Une tâche qui revient tous les deux jours, le lundi et le jeudi, ou le premier mardi du mois.", bundle: .module)
        case .calculations:
            Text("Écris 12 × 3 = et le résultat s'affiche. Les variables et les équations aussi.", bundle: .module)
        case .graphs:
            Text("Trace une fonction comme y = 2x + 1 directement dans une note.", bundle: .module)
        case .transcription:
            Text("Le texte d'un son s'écrit sur ton iPhone, sans rien envoyer.", bundle: .module)
        case .noteVersions:
            Text("Retrouve une version d'avant d'une note partagée, et remets-la si besoin.", bundle: .module)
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
        .manageSubscriptionsSheet(isPresented: $isPresented)
    }
}
