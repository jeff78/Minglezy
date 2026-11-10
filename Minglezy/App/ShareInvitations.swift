import CloudKit
import MinglezyCore
import MinglezySync
import Observation
import SwiftUI
import UIKit

/// Les invitations de partage ouvertes depuis un lien (décision D113). iOS les remet à un délégué de scène : celui-ci les passe
/// au service de synchronisation, qui les accepte et récupère la note.
@MainActor
@Observable
final class InvitationCenter {
    static let shared = InvitationCenter()

    /// Ce qu'il faut dire à l'utilisateur quand une invitation n'a pas pu être acceptée.
    var message: String?

    /// Accepte une invitation. Branché au lancement, quand les services existent.
    @ObservationIgnored var handler: (@MainActor (CKShare.Metadata) async -> Bool)?
    /// Une invitation arrivée avant que les services soient prêts.
    @ObservationIgnored private var waiting: CKShare.Metadata?

    func receive(_ metadata: CKShare.Metadata) {
        guard let handler else {
            waiting = metadata
            return
        }
        Task { await accept(metadata, with: handler) }
    }

    func start(handler: @escaping @MainActor (CKShare.Metadata) async -> Bool) {
        self.handler = handler
        if let metadata = waiting {
            waiting = nil
            Task { await accept(metadata, with: handler) }
        }
    }

    private func accept(_ metadata: CKShare.Metadata, with handler: @MainActor (CKShare.Metadata) async -> Bool) async {
        if await !handler(metadata) {
            message = String(
                localized: "Cette note n'a pas pu être ouverte. Allume la synchronisation iCloud dans les réglages, vérifie ta connexion puis ouvre de nouveau l'invitation."
            )
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    /// Lancement à froid par un lien d'invitation.
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            Task { @MainActor in InvitationCenter.shared.receive(metadata) }
        }
    }

    /// L'app est déjà ouverte.
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith cloudKitShareMetadata: CKShare.Metadata) {
        Task { @MainActor in InvitationCenter.shared.receive(cloudKitShareMetadata) }
    }
}
