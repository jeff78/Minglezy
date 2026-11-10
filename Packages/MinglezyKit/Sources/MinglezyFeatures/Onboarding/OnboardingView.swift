import GRDB
import MinglezyCore
import MinglezyUI
import SwiftUI

/// Quand afficher la bienvenue : une seule fois, sur une base vide.
public enum OnboardingState {
    private static let key = "onboardingDone"

    /// Vrai au tout premier lancement. Les données déjà présentes (réinstallation, essais précédents)
    /// font passer l'accueil directement. Les tests d'interface (`-reset-data`) l'ignorent, sauf avec `-first-launch`.
    /// `arguments` vient de l'app, qui ne transmet les arguments de test que dans les versions de développement.
    public static func shouldShow(
        services: AppServices,
        defaults: UserDefaults = .standard,
        arguments: [String] = []
    ) -> Bool {
        if arguments.contains("-first-launch") {
            defaults.set(false, forKey: key)
            return true
        }
        if arguments.contains("-reset-data") {
            markDone(defaults: defaults)
            return false
        }
        if defaults.bool(forKey: key) { return false }
        let hasContent =
            (try? services.database.reader.read { db in
                try Note.filter(Column("deletedAt") == nil).fetchCount(db) > 0
                    || TaskItem.filter(Column("deletedAt") == nil).fetchCount(db) > 0
                    || Space.filter(Column("deletedAt") == nil).fetchCount(db) > 0
            }) ?? false
        if hasContent {
            markDone(defaults: defaults)
            return false
        }
        return true
    }

    public static func markDone(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }
}

/// Bienvenue puis choix facultatif d'un modèle. Aucun compte, aucun formulaire, aucune permission.
public struct OnboardingView: View {
    private enum Step {
        case welcome
        case templates
    }

    private let services: AppServices
    private let onFinish: () -> Void
    @State private var step: Step = .welcome
    @State private var isInstalling = false
    /// « Réduire les animations » : les écrans se remplacent en fondu, sans glisser (D137).
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameter onFinish: appelé quand le modèle est installé (ou ignoré) : l'app ouvre alors la première note.
    public init(services: AppServices, onFinish: @escaping () -> Void) {
        self.services = services
        self.onFinish = onFinish
    }

    public var body: some View {
        ZStack {
            switch step {
            case .welcome:
                welcome
                    .transition(
                        reduceMotion ? .opacity : .asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity))
                    )
            case .templates:
                templates
                    .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.smooth, value: step)
    }

    // MARK: - Bienvenue

    /// Comme l'accueil des apps d'Apple : un titre, trois atouts avec leur symbole, et le bouton en bas. Le contenu défile
    /// aux plus grandes tailles de texte, au lieu de se couper (D137).
    private var welcome: some View {
        ScrollView {
            VStack(spacing: 36) {
                Text("Bienvenue sur Minglezy", bundle: .module)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .padding(.top, 56)
                VStack(alignment: .leading, spacing: 24) {
                    WelcomeFeature(
                        symbol: "square.and.pencil",
                        title: Text("Écris tout de suite", bundle: .module),
                        detail: Text("Une note s'ouvre dès que tu lances l'app.", bundle: .module)
                    )
                    WelcomeFeature(
                        symbol: "folder",
                        title: Text("Range sans effort", bundle: .module),
                        detail: Text("Dossiers, étiquettes et tâches, sans rien à configurer.", bundle: .module)
                    )
                    WelcomeFeature(
                        symbol: "magnifyingglass",
                        title: Text("Retrouve tout", bundle: .module),
                        detail: Text("La recherche fonctionne même sans connexion.", bundle: .module)
                    )
                }
            }
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                step = .templates
            } label: {
                Text("Commencer", bundle: .module)
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            // Un bouton plein, pas de verre : le texte blanc garde son contraste sur l'accent.
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .accessibilityIdentifier("onboarding.start")
            .padding(.horizontal, 24)
            .padding(.top, 12)
            .padding(.bottom, 16)
            // Le texte qui défile passe sous le bouton sans se mêler à lui.
            .background(Color(.systemBackground))
        }
        .background(Color(.systemBackground))
    }

    // MARK: - Modèles

    /// Une liste groupée du système, comme les réglages : le verre est réservé aux commandes qui flottent sur le contenu
    /// (D137).
    private var templates: some View {
        List {
            // Le titre est une rangée sans fond et non l'en-tête de la section : un en-tête de liste se coupe sur
            // une ligne et se grise, « Par où veux-tu com… » sur un petit iPhone (L4).
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Par où veux-tu commencer ?", bundle: .module)
                        .font(.largeTitle.bold())
                        .foregroundStyle(.primary)
                        .accessibilityAddTraits(.isHeader)
                    Text(
                        "Choisis un modèle pour avoir quelques dossiers prêts, ou pars de zéro. Tu pourras tout changer ensuite.",
                        bundle: .module
                    )
                    .font(.body)
                    .foregroundStyle(.readableSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 32)
                // La rangée garde les coins arrondis de la carte : la marge du bas éloigne la dernière ligne du coin,
                // qui en rognait la première lettre.
                .padding(.bottom, 24)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }
            Section {
                ForEach(StarterTemplate.allCases) { template in
                    TemplateRow(template: template) { choose(template) }
                        .disabled(isInstalling)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(0)
    }

    private func choose(_ template: StarterTemplate) {
        isInstalling = true
        Task {
            // Un échec ne doit jamais bloquer : l'utilisateur arrive quand même dans sa première note.
            _ = try? await services.spaces.install(template)
            onFinish()
        }
    }
}

/// Un atout de l'app sur l'écran de bienvenue : un symbole, un titre et une phrase.
private struct WelcomeFeature: View {
    let symbol: String
    let title: Text
    let detail: Text

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(.tint)
                .frame(width: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                title.font(.headline)
                detail.foregroundStyle(.readableSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct TemplateRow: View {
    let template: StarterTemplate
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.headline).foregroundStyle(.primary)
                    detail.font(.subheadline).foregroundStyle(.readableSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("onboarding.template.\(template.rawValue)")
    }

    private var symbol: String {
        switch template {
        case .personal: "house"
        case .studies: "graduationcap"
        case .work: "briefcase"
        case .projects: "lightbulb"
        case .empty: "doc"
        }
    }

    private var title: Text {
        switch template {
        case .personal: Text("Personnel", bundle: .module)
        case .studies: Text("Études", bundle: .module)
        case .work: Text("Travail", bundle: .module)
        case .projects: Text("Projets", bundle: .module)
        case .empty: Text("Sans modèle", bundle: .module)
        }
    }

    private var detail: Text {
        switch template {
        case .personal: Text("Des dossiers pour la maison, la santé et les loisirs.", bundle: .module)
        case .studies: Text("Des dossiers pour tes cours, tes révisions et tes examens.", bundle: .module)
        case .work: Text("Des dossiers pour tes réunions, tes documents et ce que tu dois suivre.", bundle: .module)
        case .projects: Text("Des dossiers pour tes clients, tes idées et tes projets.", bundle: .module)
        case .empty: Text("Rien de prêt, tu commences avec une page blanche.", bundle: .module)
        }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        OnboardingView(services: services) {}
    }
}
