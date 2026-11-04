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
                    .transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
            case .templates:
                templates
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .background(Color(.systemBackground))
        .animation(.smooth, value: step)
    }

    // MARK: - Bienvenue

    private var welcome: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "square.and.pencil")
                .font(.system(size: 64, weight: .semibold))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Bienvenue sur Minglezy", bundle: .module)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            Text("Écris tout de suite, Minglezy t'aide à tout ranger sans complication.", bundle: .module)
                .font(.title3)
                .foregroundStyle(.readableSecondary)
                .multilineTextAlignment(.center)
            Spacer()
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
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
    }

    // MARK: - Modèles

    private var templates: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Par où veux-tu commencer ?", bundle: .module)
                    .font(.largeTitle.bold())
                Text(
                    "Choisis un modèle pour avoir quelques dossiers prêts, ou pars d'un espace vide. Tu pourras tout changer ensuite.",
                    bundle: .module
                )
                .foregroundStyle(.readableSecondary)
            }
            .padding(.top, 48)

            ScrollView {
                VStack(spacing: 12) {
                    ForEach(StarterTemplate.allCases) { template in
                        TemplateCard(template: template) { choose(template) }
                            .disabled(isInstalling)
                    }
                }
                .padding(.bottom, 24)
            }
        }
        .padding(.horizontal, 24)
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

private struct TemplateCard: View {
    let template: StarterTemplate
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.headline)
                    detail.font(.subheadline).foregroundStyle(.readableSecondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("onboarding.template.\(template.rawValue)")
    }

    private var symbol: String {
        switch template {
        case .personal: "house"
        case .studies: "graduationcap"
        case .work: "briefcase"
        case .projects: "target"
        case .empty: "doc"
        }
    }

    private var title: Text {
        switch template {
        case .personal: Text("Personnel", bundle: .module)
        case .studies: Text("Études", bundle: .module)
        case .work: Text("Travail", bundle: .module)
        case .projects: Text("Projets", bundle: .module)
        case .empty: Text("Espace vide", bundle: .module)
        }
    }

    private var detail: Text {
        switch template {
        case .personal: Text("Des dossiers pour la maison, la santé et les loisirs.", bundle: .module)
        case .studies: Text("Des dossiers pour tes cours, tes révisions et tes examens.", bundle: .module)
        case .work: Text("Des dossiers pour tes réunions, tes documents et ce que tu dois suivre.", bundle: .module)
        case .projects: Text("Des dossiers pour tes clients et tes idées, et un premier projet.", bundle: .module)
        case .empty: Text("Rien de prêt, tu commences avec une page blanche.", bundle: .module)
        }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        OnboardingView(services: services) {}
    }
}
