import CryptoKit
import MinglezyCore
import SwiftUI

/// Verrouiller une note, la reverrouiller, retirer son verrou (décisions D94 et D95).
extension NoteEditorContent {
    /// Le verrou est montré à tous depuis que les fichiers des notes verrouillées sont chiffrés (D129).
    @ViewBuilder
    var lockButtons: some View {
        Group {
            if model.isLocked {
                Button {
                    relockNow()
                } label: {
                    Label {
                        Text("Verrouiller maintenant", bundle: .module)
                    } icon: {
                        Image(systemName: "lock")
                    }
                }
                .accessibilityIdentifier("note.menu.lockNow")
                Button {
                    model.removeLock()
                } label: {
                    Label {
                        Text("Retirer le verrou", bundle: .module)
                    } icon: {
                        Image(systemName: "lock.open")
                    }
                }
                .accessibilityIdentifier("note.menu.removeLock")
            } else {
                Button {
                    startLocking()
                } label: {
                    Label {
                        Text("Verrouiller la note", bundle: .module)
                    } icon: {
                        Image(systemName: "lock")
                    }
                }
                .accessibilityIdentifier("note.menu.lock")
            }
        }
    }

    /// Verrouille la note si elle peut l'être. Sans mot de passe sur l'appareil, il est créé d'abord.
    /// Verrouiller une nouvelle note est une fonction Plus (décision D127) : sans abonnement, l'écran d'abonnement s'ouvre,
    /// et la note se verrouille si l'utilisateur s'abonne. Ouvrir une note déjà verrouillée n'y est jamais soumis.
    func startLocking() {
        guard !model.hasLinkedTasks else {
            showsLockBlocked = true
            return
        }
        plusGate.perform(.noteLock, entitlements: services.entitlements) { lockAfterAccess() }
    }

    private func lockAfterAccess() {
        if let key = services.noteLock.key {
            model.lock(with: key)
            return
        }
        Task {
            let exists = (try? await services.noteLock.hasPassword()) ?? false
            lockPrompt = exists ? .enter : .create
        }
    }

    /// Oublie les clés des notes et tout ce qui a été lu de leurs fichiers : copies déchiffrées et aperçus gardés en mémoire.
    func lockNotes() {
        services.noteLock.lock()
        AttachmentThumbnails.forgetAll()
    }

    /// Enregistre la note chiffrée, oublie la clé et revient à l'écran du cadenas.
    func relockNow() {
        Task {
            model.captureContent()
            await model.flush()
            lockNotes()
            onRelock()
        }
    }
}
