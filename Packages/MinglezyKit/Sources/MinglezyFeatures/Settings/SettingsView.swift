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
        case .upToDate, .syncing, .offline, .failed, .quotaExceeded: true
        default: false
        }
    }

    func setOn(_ on: Bool) {
        Task { await sync.setEnabled(on) }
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
                "Minglezy reste gratuit. Plus ajoute des fonctions en plus, sans rien retirer. Si ton abonnement s'arrête, tu gardes tout ce que tu as créé et tu peux toujours le lire et l'exporter.",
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
                "Un fichier ZIP avec tes notes en Markdown, tes images et tes tâches en Markdown et en CSV. Tu peux le garder ou l'ouvrir dans une autre app, tes données t'appartiennent.",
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
                "Tes notes, tes tâches et tes images sont envoyées dans ton espace iCloud privé. Personne d'autre que toi ne peut les lire, pas même Minglezy.",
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
                "Tes notes, tes tâches et tes images sont effacées d'iCloud. Chaque appareil garde sa copie, mais la synchronisation s'arrête.",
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

/// La phrase qui décrit l'état de la synchronisation.
struct SyncStatusText: View {
    let status: SyncStatus

    var body: some View {
        switch status {
        case .unavailable:
            Text("La synchronisation n'est pas disponible dans cette version.", bundle: .module)
        case .disabled:
            Text("La synchronisation est coupée. Tes notes restent sur cet iPhone.", bundle: .module)
        case .cloudDataDeleted:
            Text(
                "Tes données iCloud ont été supprimées depuis un autre appareil. La synchronisation s'est arrêtée et tes notes restent sur cet iPhone.",
                bundle: .module
            )
        case .noAccount:
            Text(
                "Aucun compte iCloud n'est connecté. Tes notes restent sur cet iPhone. Pour les retrouver ailleurs, connecte-toi à iCloud dans les réglages de l'iPhone.",
                bundle: .module
            )
        case .restricted:
            Text("iCloud est limité sur cet iPhone. Tes notes restent sur cet iPhone.", bundle: .module)
        case .offline:
            Text("Pas de réseau pour le moment. Tes modifications partiront dès que la connexion reviendra.", bundle: .module)
        case .quotaExceeded:
            Text(
                "Ton stockage iCloud est plein. Libère de la place dans les réglages iCloud pour reprendre la synchronisation. Tes notes restent sur cet iPhone.",
                bundle: .module
            )
        case .syncing:
            Text("Synchronisation en cours.", bundle: .module)
        case .upToDate(let lastSync):
            if let lastSync {
                Text("Tout est à jour. Dernière synchronisation \(lastSync.formatted(.relative(presentation: .named))).", bundle: .module)
            } else {
                Text("Tout est à jour.", bundle: .module)
            }
        case .failed:
            Text("La synchronisation a rencontré un problème. Elle réessaiera toute seule.", bundle: .module)
        }
    }

    static func symbol(for status: SyncStatus) -> String {
        switch status {
        case .upToDate: "checkmark.icloud"
        case .syncing: "arrow.triangle.2.circlepath.icloud"
        case .offline: "icloud.slash"
        case .noAccount, .restricted, .failed, .quotaExceeded, .cloudDataDeleted: "exclamationmark.icloud"
        case .disabled, .unavailable: "icloud.slash"
        }
    }

    static func color(for status: SyncStatus) -> Color {
        switch status {
        case .upToDate: .green
        case .syncing: .accentColor
        case .noAccount, .restricted, .failed, .quotaExceeded, .cloudDataDeleted: .orange
        case .offline, .disabled, .unavailable: .secondary
        }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        SettingsView(services: services)
    }
}
