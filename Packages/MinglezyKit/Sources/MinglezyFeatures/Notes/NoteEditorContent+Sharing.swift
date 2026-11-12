import MinglezyCore
import SwiftUI
import UIKit

/// L'écran de partage d'iCloud (`UICloudSharingController`) se présente lui-même, en UIKit, depuis le dernier écran présenté
/// de la fenêtre. Enveloppé dans une feuille SwiftUI, il restait blanc sur un iPhone (D148).
@MainActor
enum SystemSharingPresenter {
    static func present(_ controller: UIViewController) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        guard var presenter = scene?.keyWindow?.rootViewController else { return }
        while let presented = presenter.presentedViewController, !presented.isBeingDismissed { presenter = presented }
        presenter.present(controller, animated: true)
    }
}

/// Ce qui empêche de partager, ou de quitter, une note (décision D113).
enum ShareProblem {
    case blocked(ShareBlocker)
    case unavailable
    case empty
    case leaveFailed
    case noInvitationLink

    var message: String {
        switch self {
        case .blocked(let blocker): blocker.message
        case .unavailable: String(localized: "Pour partager, allume d'abord la synchronisation iCloud dans les réglages.", bundle: .module)
        case .empty: String(localized: "Écris d'abord quelque chose dans la note pour la partager.", bundle: .module)
        case .leaveFailed: String(localized: "Tu n'as pas pu quitter cette note. Vérifie ta connexion puis réessaie.", bundle: .module)
        case .noInvitationLink:
            String(
                localized: "Le lien d'invitation n'est pas disponible pour l'instant. Vérifie ta connexion puis réessaie.",
                bundle: .module
            )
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

    /// Ouvre l'écran de partage du système. **Commencer** un partage est une fonction Plus quand elle est réservée (décision D127) :
    /// voir un partage qui existe déjà reste libre, comme y écrire.
    func openSharing() {
        if share == nil {
            plusGate.perform(.collaboration, entitlements: services.entitlements) { presentSharing() }
        } else {
            presentSharing()
        }
    }

    /// Une note verrouillée, avec des tâches liées, ou reçue d'une autre personne ne peut pas être partagée, et on dit pourquoi.
    private func presentSharing() {
        Task {
            guard await model.persistedSnapshot() != nil else {
                shareProblem = .empty
                return
            }
            if let blocker = try? await services.shares.blocker(forNote: model.noteId) {
                shareProblem = .blocked(blocker)
                return
            }
            // Pour être prévenu des changements des autres, l'autorisation se demande ici, au premier partage (décision D16).
            _ = await services.reminders.requestPermission()
            let title = model.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let controller = await services.sharing.sharingController(
                forNote: model.noteId,
                title: title.isEmpty ? String(localized: "Note", bundle: .module) : title
            )
            guard let controller else {
                shareProblem = .unavailable
                return
            }
            SystemSharingPresenter.present(controller)
        }
    }

    /// Envoie l'adresse d'invitation de la note, par Messages, WhatsApp, Mail ou le canal de son choix. Seules les personnes déjà
    /// invitées (« Accorder l'accès ») peuvent s'en servir.
    func sendInvitationLink() {
        Task {
            guard let url = await services.sharing.invitationURL(forNote: model.noteId) else {
                shareProblem = .noInvitationLink
                return
            }
            SystemSharingPresenter.present(UIActivityViewController(activityItems: [url], applicationActivities: nil))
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
            SystemSharingPresenter.present(controller)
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
        if Collaboration.isEnabled, let share {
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
        if Collaboration.isEnabled {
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
    }

    /// Le menu « Envoyer le lien d'invitation » : seulement pour le propriétaire d'une note déjà partagée.
    @ViewBuilder
    var invitationLinkMenuButton: some View {
        if Collaboration.isEnabled, share != nil, !isReceived {
            Button {
                sendInvitationLink()
            } label: {
                Label {
                    Text("Envoyer le lien d'invitation", bundle: .module)
                } icon: {
                    Image(systemName: "link")
                }
            }
            .accessibilityIdentifier("note.menu.invitationLink")
        }
    }

    /// Les personnes qu'on peut mentionner : celles du partage, sauf soi.
    var mentionCandidates: [SharedPerson] {
        share?.participants.filter { !$0.isCurrentUser } ?? []
    }

    /// On mentionne dans une note partagée qu'on peut modifier, quand d'autres personnes y sont.
    static func canMention(_ info: ShareInfo?) -> Bool {
        guard let info, info.canEdit else { return false }
        return info.participants.contains { !$0.isCurrentUser }
    }

    /// Voir ce que les autres ont fait dans la note, et couper ou rétablir les notifications.
    @ViewBuilder
    var activityMenuButton: some View {
        if Collaboration.isEnabled, share != nil {
            Button {
                showsActivity = true
            } label: {
                Label {
                    Text("Activité", bundle: .module)
                } icon: {
                    Image(systemName: "clock.arrow.circlepath")
                }
            }
            .accessibilityIdentifier("note.menu.activity")
            // L'historique des versions est une fonction de Minglezy Plus (D129). Les versions sont gardées même sans abonnement.
            Button {
                plusGate.perform(.noteVersions, entitlements: services.entitlements) { showsVersions = true }
            } label: {
                plusGate.menuLabel(Text("Historique des versions", bundle: .module), symbol: "clock.badge.checkmark", for: .noteVersions)
            }
            .accessibilityIdentifier("note.menu.versions")
        }
    }

    /// Surligne ce que d'autres ont modifié depuis qu'on a vu la note.
    func observeHighlights() async {
        do {
            for try await texts in services.activity.observeHighlights(noteId: model.noteId) {
                model.controller.setHighlights(texts)
            }
        } catch {}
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
            for try await info in services.shares.observe(note: model.noteId) {
                share = info
                model.controller.isReadOnly = info?.canEdit == false || model.isUnreadable
                model.controller.canMention = Self.canMention(info)
            }
        } catch {}
    }

    /// Suit la note : ce que les autres y écrivent s'affiche sans la rouvrir. En lecture seule, la nouvelle version la remplace.
    /// En modification, elle est fusionnée avec ce qu'on tape, bloc par bloc (jalon 3). Une note qui n'est pas partagée garde la
    /// règle de la copie en conflit (D30).
    func observeReceivedContent() async {
        guard share != nil else { return }
        do {
            for try await fresh in services.notes.observe(id: model.noteId) {
                guard let fresh else { continue }
                if isReadOnly {
                    model.showReceived(fresh)
                } else {
                    model.receive(fresh)
                }
            }
        } catch {}
    }
}

/// Les personnes qu'on peut mentionner, proposées quand on tape « @ ».
struct MentionPicker: View {
    let people: [SharedPerson]
    let onPick: (SharedPerson) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(people) { person in
                Button {
                    onPick(person)
                    dismiss()
                } label: {
                    Label {
                        Text(person.name)
                    } icon: {
                        Image(systemName: "at")
                    }
                }
                .accessibilityIdentifier("mention.\(person.name)")
            }
            .navigationTitle(Text("Mentionner", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Annuler", bundle: .module)
                    }
                    .accessibilityIdentifier("mention.cancel")
                }
            }
        }
        .presentationDetents([.medium])
    }
}
