import MinglezyCore
import SwiftUI

/// La phrase qui décrit l'état de la synchronisation.
struct SyncStatusText: View {
    let status: SyncStatus

    var body: some View {
        switch status {
        case .unavailable:
            Text("La synchronisation n'est pas disponible dans cette version.", bundle: .module)
        case .disabled:
            Text("La synchronisation est coupée. Tes notes restent sur cet iPhone.", bundle: .module)
        case .cloudDataDeleted(.otherDevice):
            Text(
                """
                Tes données iCloud ont été supprimées depuis un autre appareil. La synchronisation s'est arrêtée et \
                tes notes restent sur cet iPhone.
                """,
                bundle: .module
            )
        case .cloudDataDeleted(.iCloudSettings):
            Text(
                """
                Tes données iCloud ont été supprimées depuis les réglages d'iCloud. La synchronisation s'est arrêtée \
                et tes notes restent sur cet iPhone.
                """,
                bundle: .module
            )
        case .itemTooLarge:
            Text(
                """
                Une note ou une tâche est trop longue pour iCloud. Elle reste sur cet iPhone et partira dès que tu \
                l'auras raccourcie.
                """,
                bundle: .module
            )
        case .noAccount:
            Text(
                """
                Aucun compte iCloud n'est connecté. Tes notes restent sur cet iPhone. Pour les retrouver ailleurs, \
                connecte-toi à iCloud dans les réglages de l'iPhone.
                """,
                bundle: .module
            )
        case .restricted:
            Text("iCloud est limité sur cet iPhone. Tes notes restent sur cet iPhone.", bundle: .module)
        case .offline:
            Text("Pas de réseau pour le moment. Tes modifications partiront dès que la connexion reviendra.", bundle: .module)
        case .quotaExceeded:
            Text(
                """
                Ton stockage iCloud est plein. Libère de la place dans les réglages iCloud pour reprendre la \
                synchronisation. Tes notes restent sur cet iPhone.
                """,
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
        case .noAccount, .restricted, .failed, .quotaExceeded, .cloudDataDeleted, .itemTooLarge: "exclamationmark.icloud"
        case .disabled, .unavailable: "icloud.slash"
        }
    }

    static func color(for status: SyncStatus) -> Color {
        switch status {
        case .upToDate: .green
        case .syncing: .accentColor
        case .noAccount, .restricted, .failed, .quotaExceeded, .cloudDataDeleted, .itemTooLarge: .orange
        case .offline, .disabled, .unavailable: .secondary
        }
    }
}
