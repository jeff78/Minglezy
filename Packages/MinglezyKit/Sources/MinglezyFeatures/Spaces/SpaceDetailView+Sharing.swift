import MinglezyCore
import SwiftUI

/// Partager un dossier entier, voir avec qui il l'est, le quitter (décision D113).
extension SpaceDetailView {
    /// Le dossier est la racine d'un partage reçu : on peut le quitter. Un sous-dossier d'un dossier partagé est au propriétaire.
    private var isReceivedRoot: Bool { share?.isReceived == true && share?.itemId == spaceId }

    private var ownerName: String {
        share?.participants.first { $0.role == .owner }?.name ?? String(localized: "quelqu'un", bundle: .module)
    }

    func observeSharing() async {
        do {
            for try await info in services.shares.observe(space: spaceId) { share = info }
        } catch {}
    }

    /// Le bouton en haut du dossier qui dit avec qui il est partagé, et ouvre le partage.
    @ViewBuilder
    var shareBanner: some View {
        if let share {
            let others = max(0, share.participants.count - 1)
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    openSharing()
                } label: {
                    Label {
                        if share.isReceived {
                            Text("Partagé par \(ownerName)", bundle: .module)
                        } else if others == 1 {
                            Text("Partagé avec 1 personne", bundle: .module)
                        } else if others > 1 {
                            Text("Partagé avec \(others) personnes", bundle: .module)
                        } else {
                            Text("Partagé", bundle: .module)
                        }
                    } icon: {
                        Image(systemName: "person.2.fill")
                    }
                }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("space.share")
                if !share.canEdit {
                    Text("Tu peux lire ce dossier, pas le modifier.", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.readableSecondary)
                        .accessibilityIdentifier("space.readOnly")
                }
            }
        }
    }

    /// Ouvre l'écran de partage du système. Un dossier reçu montre ses personnes et se quitte depuis cet écran.
    /// **Commencer** un partage est une fonction Plus quand elle est réservée (décision D127) : voir un partage existant reste libre.
    func openSharing() {
        if share == nil {
            plusGate.perform(.collaboration, entitlements: services.entitlements) { presentSharing() }
        } else {
            presentSharing()
        }
    }

    private func presentSharing() {
        Task {
            if share?.isReceived != true, let blocker = try? await services.shares.blocker(forSpace: spaceId) {
                shareProblem = .blocked(blocker)
                return
            }
            // Pour être prévenu des changements des autres, l'autorisation se demande ici, au premier partage (décision D16).
            _ = await services.reminders.requestPermission()
            let title = model.contents?.space?.name ?? String(localized: "Dossier", bundle: .module)
            guard let controller = await services.sharing.sharingController(forSpace: spaceId, title: title) else {
                shareProblem = .unavailable
                return
            }
            sharePresentation = SharePresentation(controller: controller)
        }
    }

    @ViewBuilder
    var shareMenuButton: some View {
        if share?.isReceived != true || isReceivedRoot {
            Button {
                openSharing()
            } label: {
                Label {
                    if share == nil {
                        Text("Partager", bundle: .module)
                    } else {
                        Text("Voir le partage", bundle: .module)
                    }
                } icon: {
                    Image(systemName: "person.crop.circle.badge.plus")
                }
            }
            .accessibilityIdentifier("space.menu.share")
        }
    }

    @ViewBuilder
    var activityMenuButton: some View {
        if share != nil {
            Button {
                showsActivity = true
            } label: {
                Label {
                    Text("Activité", bundle: .module)
                } icon: {
                    Image(systemName: "clock.arrow.circlepath")
                }
            }
            .accessibilityIdentifier("space.menu.activity")
        }
    }

    /// Supprimer le dossier, ou le quitter quand une autre personne l'a partagé. Un sous-dossier d'un dossier partagé ne se supprime pas.
    @ViewBuilder
    var deleteMenuButton: some View {
        if isReceivedRoot {
            Button(role: .destructive) {
                Task {
                    if await services.sharing.leave(spaceId: spaceId) {
                        dismiss()
                    } else {
                        shareProblem = .leaveFailed
                    }
                }
            } label: {
                Label {
                    Text("Quitter le dossier", bundle: .module)
                } icon: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                }
            }
            .accessibilityIdentifier("space.menu.leave")
        } else if share?.isReceived != true {
            Button(role: .destructive) {
                Task {
                    await services.discardSpaces(ids: [spaceId])
                    dismiss()
                }
            } label: {
                Label {
                    Text("Supprimer", bundle: .module)
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }
    }
}
