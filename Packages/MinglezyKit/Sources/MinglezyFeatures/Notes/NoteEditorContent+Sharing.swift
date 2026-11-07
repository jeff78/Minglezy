import MinglezyCore
import SwiftUI
import UIKit

/// L'écran de partage du système, présenté dans une feuille.
struct SharePresentation: Identifiable {
    let id = UUID()
    let controller: UIViewController
}

struct ShareControllerHost: UIViewControllerRepresentable {
    let controller: UIViewController

    func makeUIViewController(context: Context) -> UIViewController { controller }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

/// Ce qui empêche de partager, ou de quitter, une note (décision D113).
enum ShareProblem {
    case blocked(ShareBlocker)
    case unavailable
    case empty
    case leaveFailed

    var message: String {
        switch self {
        case .blocked(let blocker): blocker.message
        case .unavailable: "Pour partager, allume d'abord la synchronisation iCloud dans les réglages."
        case .empty: "Écris d'abord quelque chose dans la note pour la partager."
        case .leaveFailed: "Tu n'as pas pu quitter cette note. Vérifie ta connexion puis réessaie."
        }
    }
}

/// Partager une note, la lire sans pouvoir la modifier, la quitter.
extension NoteEditorContent {
    /// Vrai quand la note t'a été partagée en lecture seule.
    var isReadOnly: Bool { share?.canEdit == false }

    /// Vrai quand la note appartient à quelqu'un d'autre.
    var isReceived: Bool { share?.isReceived == true }

    /// La personne qui a partagé la note avec toi.
    private var ownerName: String {
        share?.participants.first { $0.role == .owner }?.name ?? String(localized: "quelqu'un", bundle: .module)
    }

    /// Ouvre l'écran de partage du système. Une note verrouillée, avec des tâches liées, ou reçue d'une autre personne
    /// ne peut pas être partagée, et on dit pourquoi.
    func openSharing() {
        Task {
            guard await model.persistedSnapshot() != nil else {
                shareProblem = .empty
                return
            }
            if let blocker = try? await services.shares.blocker(forNote: model.noteId) {
                shareProblem = .blocked(blocker)
                return
            }
            let title = model.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let controller = await services.sharing.sharingController(
                forNote: model.noteId,
                title: title.isEmpty ? String(localized: "Note", bundle: .module) : title
            )
            guard let controller else {
                shareProblem = .unavailable
                return
            }
            sharePresentation = SharePresentation(controller: controller)
        }
    }

    /// Voir les personnes d'une note reçue, ou la quitter. Pour une note reçue, le blocage « reçue » ne s'applique pas : on ne
    /// gère pas ses personnes, mais l'écran du système les montre et propose de quitter.
    func openReceivedSharing() {
        Task {
            let controller = await services.sharing.sharingController(forNote: model.noteId, title: model.title)
            guard let controller else {
                shareProblem = .unavailable
                return
            }
            sharePresentation = SharePresentation(controller: controller)
        }
    }

    /// Quitte une note reçue : elle disparaît d'ici, les autres personnes la gardent.
    func leaveNote() {
        Task {
            if await services.sharing.leave(noteId: model.noteId) {
                dismiss()
            } else {
                shareProblem = .leaveFailed
            }
        }
    }

    /// Le bouton sous le titre qui dit avec qui la note est partagée, et ouvre le partage.
    @ViewBuilder
    var shareButton: some View {
        if let share {
            let others = max(0, share.participants.count - 1)
            Button {
                isReceived ? openReceivedSharing() : openSharing()
            } label: {
                Label {
                    if isReceived {
                        Text("Partagée par \(ownerName)", bundle: .module)
                    } else if others == 1 {
                        Text("Partagée avec 1 personne", bundle: .module)
                    } else if others > 1 {
                        Text("Partagée avec \(others) personnes", bundle: .module)
                    } else {
                        Text("Partagée", bundle: .module)
                    }
                } icon: {
                    Image(systemName: "person.2.fill")
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .accessibilityIdentifier("note.share")
        }
    }

    /// Une phrase sous le titre quand la note ne se modifie pas.
    @ViewBuilder
    var readOnlyBanner: some View {
        if isReadOnly {
            Text("Tu peux lire cette note, pas la modifier.", bundle: .module)
                .font(.footnote)
                .foregroundStyle(.readableSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
                .accessibilityIdentifier("note.readOnly")
        }
    }

    /// Le menu « Partager » : partager la note, ou voir ceux avec qui elle l'est.
    @ViewBuilder
    var shareMenuButton: some View {
        Button {
            isReceived ? openReceivedSharing() : openSharing()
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
        .accessibilityIdentifier("note.menu.share")
    }

    /// Supprimer la note, ou la quitter quand elle vient d'une autre personne.
    @ViewBuilder
    var deleteMenuButton: some View {
        if isReceived {
            Button(role: .destructive) {
                leaveNote()
            } label: {
                Label {
                    Text("Quitter la note", bundle: .module)
                } icon: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                }
            }
            .accessibilityIdentifier("note.menu.leave")
        } else {
            Button(role: .destructive) {
                Task {
                    await model.delete()
                    dismiss()
                }
            } label: {
                Label {
                    Text("Supprimer la note", bundle: .module)
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }
    }

    /// Suit l'état de partage de la note, et en lecture seule, la version que le propriétaire modifie.
    func observeSharing() async {
        do {
            for try await info in services.shares.observe(model.noteId) {
                share = info
                model.controller.isReadOnly = info?.canEdit == false
            }
        } catch {}
    }

    func observeReceivedContent() async {
        guard isReadOnly else { return }
        do {
            for try await fresh in services.notes.observe(id: model.noteId) {
                if let fresh { model.showReceived(fresh) }
            }
        } catch {}
    }
}
