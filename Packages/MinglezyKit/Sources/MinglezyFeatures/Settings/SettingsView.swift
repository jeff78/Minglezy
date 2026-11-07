import CoreTransferable
import MinglezyCore
import MinglezyStore
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// L'archive d'export, construite seulement quand l'utilisateur choisit où l'envoyer dans la feuille de partage.
struct ExportArchive: Transferable {
    let service: ExportService

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .zip) { archive in
            SentTransferredFile(try await archive.service.makeArchive().url)
        }
    }
}

/// Suit l'état de la synchronisation pour l'afficher dans les réglages.
@MainActor
@Observable
final class SyncSettingsModel {
    private(set) var status: SyncStatus = .unavailable
    var isDeleting = false
    var deletionFailed = false

    private let sync: any SyncControlling

    init(sync: any SyncControlling) {
        self.sync = sync
    }

    func observe() async {
        for await status in sync.updates() {
            self.status = status
        }
    }

    /// Vrai quand la synchronisation est allumée, qu'elle fonctionne ou qu'elle attende quelque chose.
    var isOn: Bool {
        switch status {
        case .disabled, .cloudDataDeleted, .unavailable: false
        default: true
        }
    }

    var canToggle: Bool { status != .unavailable }

    /// « Synchroniser maintenant » n'a de sens que si un échange est possible.
    var canSyncNow: Bool {
        switch status {
        case .upToDate, .syncing, .offline, .failed, .quotaExceeded, .itemTooLarge: true
        default: false
        }
    }

    func setOn(_ enabled: Bool) {
        Task { await sync.setEnabled(enabled) }
    }

    func syncNow() {
        Task { await sync.syncNow() }
    }

    func deleteCloudData() async {
        isDeleting = true
        deletionFailed = !(await sync.deleteCloudData())
        isDeleting = false
    }
}

/// Suit l'abonnement Minglezy Plus pour l'afficher dans les réglages.
@MainActor
@Observable
final class PlusSettingsModel {
    private(set) var isActive = false
    var restoreMessage: RestoreMessage?

    enum RestoreMessage: Identifiable {
        case restored
        case nothingFound
        case failed
        var id: Self { self }
    }

    private let entitlements: any EntitlementProviding

    init(entitlements: any EntitlementProviding) {
        self.entitlements = entitlements
    }

    func observe() async {
        for await active in entitlements.updates() {
            isActive = active
        }
    }

    func restore() async {
        do {
            try await entitlements.restorePurchases()
            restoreMessage = await entitlements.isPlusActive() ? .restored : .nothingFound
        } catch {
            restoreMessage = .failed
        }
    }
}

/// Les réglages de l'app, ouverts depuis l'accueil.
public struct SettingsView: View {
    private let services: AppServices
    @State private var sync: SyncSettingsModel
    @State private var plus: PlusSettingsModel
    @State private var showsPaywall = false
    @State private var confirmsDeletion = false
    @State private var hasLockPassword = false
    @State private var lockPrompt: NoteLockPasswordSheet.Mode?
    @State private var biometryKind: BiometryKind = .none
    @State private var isBiometricOn = false
    /// Vrai quand le mot de passe vient d'être demandé pour allumer Face ID ou Touch ID.
    @State private var enablesBiometricsAfterPassword = false
    @Environment(\.dismiss) private var dismiss

    public init(services: AppServices) {
        self.services = services
        _sync = State(initialValue: SyncSettingsModel(sync: services.sync))
        _plus = State(initialValue: PlusSettingsModel(entitlements: services.entitlements))
    }

    public var body: some View {
        NavigationStack {
            List {
                plusSection
                TaskRowDensitySection()
                CalendarStyleSection()
                lockSection
                exportSection
                syncSection
                dataSection
            }
            .navigationTitle(Text("Réglages", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Terminé", bundle: .module)
                    }
                    .accessibilityIdentifier("settings.done")
                }
            }
            .task { await sync.observe() }
            .task { await plus.observe() }
            .task { await refreshLockState() }
            .sheet(item: $lockPrompt) { mode in
                // Trois champs et le clavier : en grand, aucun n'est caché.
                NoteLockPasswordSheet(mode: mode, services: services) {
                    if enablesBiometricsAfterPassword, mode == .enter {
                        isBiometricOn = (try? services.noteLock.enableBiometricUnlock()) != nil
                    }
                    enablesBiometricsAfterPassword = false
                    // Les clés ouvertes pour régler les réglages ne restent pas ouvertes.
                    services.noteLock.lock()
                    Task { await refreshLockState() }
                }
                .presentationDetents([.large])
            }
        }
        .plusPaywall(isPresented: $showsPaywall, services: services)
        .accessibilityIdentifier("settings")
    }

    // MARK: - Minglezy Plus

    private var plusSection: some View {
        Section {
            if plus.isActive {
                Label {
                    Text("Minglezy Plus est actif.", bundle: .module)
                } icon: {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                }
                .accessibilityIdentifier("settings.plus.active")
                ManageSubscriptionButton {
                    Text("Gérer l'abonnement", bundle: .module)
                }
                .accessibilityIdentifier("settings.plus.manage")
            } else {
                Button {
                    showsPaywall = true
                } label: {
                    Label {
                        Text("Découvrir Minglezy Plus", bundle: .module)
                    } icon: {
                        Image(systemName: "sparkles")
                    }
                }
                .accessibilityIdentifier("settings.plus.discover")
            }
            Button {
                Task { await plus.restore() }
            } label: {
                Text("Restaurer les achats", bundle: .module)
            }
            .accessibilityIdentifier("settings.plus.restore")
        } header: {
            Text("Minglezy Plus", bundle: .module)
        } footer: {
            Text(
                """
                Minglezy reste gratuit. Plus ajoute des fonctions en plus, sans rien retirer. Si ton abonnement \
                s'arrête, tu gardes tout ce que tu as créé et tu peux toujours le lire et l'exporter.
                """,
                bundle: .module
            )
        }
        .alert(item: $plus.restoreMessage) { message in
            switch message {
            case .restored:
                Alert(
                    title: Text("Achats restaurés", bundle: .module),
                    message: Text("Minglezy Plus est de nouveau actif sur cet iPhone.", bundle: .module)
                )
            case .nothingFound:
                Alert(
                    title: Text("Aucun abonnement trouvé", bundle: .module),
                    message: Text("Cet identifiant Apple n'a pas d'abonnement Minglezy Plus actif.", bundle: .module)
                )
            case .failed:
                Alert(
                    title: Text("Les achats n'ont pas pu être restaurés", bundle: .module),
                    message: Text("Vérifie ta connexion, puis réessaie.", bundle: .module)
                )
            }
        }
    }

    // MARK: - Export

    /// Le mot de passe des notes verrouillées, seulement une fois qu'il existe (décision D97).
    @ViewBuilder
    private var lockSection: some View {
        if hasLockPassword {
            Section {
                if biometryKind != .none {
                    Toggle(isOn: biometricBinding) {
                        Text("Déverrouiller avec \(biometryKind.name)", bundle: .module)
                    }
                    .accessibilityIdentifier("settings.lock.biometrics")
                }
                Button {
                    lockPrompt = .change
                } label: {
                    Text("Changer le mot de passe", bundle: .module)
                }
                .accessibilityIdentifier("settings.lock.change")
                Button {
                    lockPrompt = .reset
                } label: {
                    Text("J'ai oublié le mot de passe", bundle: .module)
                }
                .accessibilityIdentifier("settings.lock.reset")
            } header: {
                Text("Notes verrouillées", bundle: .module)
            }
        }
    }

    /// Allumer demande d'abord le mot de passe, car les clés ne sont ouvertes qu'avec lui. Éteindre efface les clés gardées.
    private var biometricBinding: Binding<Bool> {
        Binding(
            get: { isBiometricOn },
            set: { enabled in
                if !enabled {
                    services.noteLock.disableBiometricUnlock()
                    isBiometricOn = false
                } else if services.noteLock.isUnlocked {
                    isBiometricOn = (try? services.noteLock.enableBiometricUnlock()) != nil
                } else {
                    enablesBiometricsAfterPassword = true
                    lockPrompt = .enter
                }
            }
        )
    }

    private func refreshLockState() async {
        hasLockPassword = (try? await services.noteLock.hasPassword()) ?? false
        biometryKind = services.noteLock.biometryKind
        isBiometricOn = services.noteLock.isBiometricUnlockEnabled
    }

    private var exportSection: some View {
        Section {
            ShareLink(
                item: ExportArchive(service: services.export),
                preview: SharePreview("Mes données Minglezy")
            ) {
                Label {
                    Text("Exporter mes notes et mes tâches", bundle: .module)
                } icon: {
                    Image(systemName: "square.and.arrow.up")
                }
            }
            .accessibilityIdentifier("settings.export")
        } header: {
            Text("Mes données", bundle: .module)
        } footer: {
            Text(
                """
                Un fichier ZIP avec tes notes en Markdown, tes images et tes tâches en Markdown et en CSV. Tu peux \
                le garder ou l'ouvrir dans une autre app, tes données t'appartiennent.
                """,
                bundle: .module
            )
        }
    }

    // MARK: - iCloud

    private var syncSection: some View {
        Section {
            Toggle(
                isOn: Binding(get: { sync.isOn }, set: { sync.setOn($0) })
            ) {
                Text("Synchroniser avec iCloud", bundle: .module)
            }
            .disabled(!sync.canToggle)
            .accessibilityIdentifier("settings.sync.toggle")

            Label {
                SyncStatusText(status: sync.status)
            } icon: {
                Image(systemName: SyncStatusText.symbol(for: sync.status))
                    .foregroundStyle(SyncStatusText.color(for: sync.status))
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("settings.sync.status")

            if sync.canSyncNow {
                Button {
                    sync.syncNow()
                } label: {
                    Text("Synchroniser maintenant", bundle: .module)
                }
            }
        } header: {
            Text("iCloud", bundle: .module)
        } footer: {
            Text(
                """
                Tes notes, tes tâches et tes images sont envoyées dans ton espace iCloud privé. Personne d'autre que \
                toi ne peut les lire, pas même Minglezy.
                """,
                bundle: .module
            )
        }
    }

    // MARK: - Données

    private var dataSection: some View {
        Section {
            Button(role: .destructive) {
                confirmsDeletion = true
            } label: {
                Text("Supprimer mes données iCloud", bundle: .module)
            }
            .disabled(sync.isDeleting || !sync.canToggle)
            .accessibilityIdentifier("settings.sync.delete")
        } footer: {
            Text("Tes notes restent sur cet iPhone. Elles ne sont plus envoyées ni retrouvées sur tes autres appareils.", bundle: .module)
        }
        .confirmationDialog(
            Text("Supprimer tes données iCloud ?", bundle: .module),
            isPresented: $confirmsDeletion,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                Task { await sync.deleteCloudData() }
            } label: {
                Text("Supprimer de iCloud", bundle: .module)
            }
            Button(role: .cancel) {
            } label: {
                Text("Annuler", bundle: .module)
            }
        } message: {
            Text(
                """
                Tes notes, tes tâches et tes images sont effacées d'iCloud. Chaque appareil garde sa copie, mais la \
                synchronisation s'arrête.
                """,
                bundle: .module
            )
        }
        .alert(
            Text("La suppression n'a pas pu avoir lieu", bundle: .module),
            isPresented: $sync.deletionFailed
        ) {
            Button {
            } label: {
                Text("OK", bundle: .module)
            }
        } message: {
            Text("Vérifie ta connexion, puis réessaie.", bundle: .module)
        }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        SettingsView(services: services)
    }
}
