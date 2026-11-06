import MinglezyCore
import SwiftUI

/// Écran d'édition d'une note. Une note verrouillée demande d'abord le mot de passe (décision D94), puis s'ouvre comme les autres.
public struct NoteEditorView: View {
    /// La note telle que la base la garde : chiffrée si elle est verrouillée.
    @State private var stored: Note
    @State private var unlocked: UnlockedNote?
    @State private var isNew: Bool
    /// Faux après « Verrouiller maintenant » : la note ne se rouvre pas toute seule.
    @State private var opensAutomatically = true

    private let services: AppServices
    private let autofocus: Bool
    private let startWithPhoto: Bool

    /// - Parameters:
    ///   - isNew: la note n'existe pas encore en base, elle y entre dès qu'on y écrit quelque chose.
    ///   - autofocus: ouvre le clavier dans le contenu dès l'affichage.
    ///   - startWithPhoto: ouvre tout de suite le choix d'une photo.
    public init(
        note: Note,
        services: AppServices,
        isNew: Bool = false,
        autofocus: Bool = false,
        startWithPhoto: Bool = false
    ) {
        _stored = State(initialValue: note)
        _isNew = State(initialValue: isNew)
        self.services = services
        self.autofocus = autofocus
        self.startWithPhoto = startWithPhoto
    }

    public var body: some View {
        if stored.isLocked, unlocked == nil {
            LockedNoteView(note: stored, services: services, opensAutomatically: opensAutomatically) { unlocked = $0 }
        } else {
            NoteEditorContent(
                note: stored,
                services: services,
                isNew: isNew,
                autofocus: autofocus,
                startWithPhoto: startWithPhoto,
                unlocked: unlocked,
                onRelock: relock
            )
        }
    }

    /// Relit la note chiffrée que la base garde et redemande le mot de passe.
    private func relock() {
        Task {
            guard let fresh = try? await services.notes.note(id: stored.id), fresh.isLocked else { return }
            isNew = false
            opensAutomatically = false
            unlocked = nil
            stored = fresh
        }
    }
}

/// Écran de création : une note vide avec le clavier ouvert, présentée par-dessus l'app.
public struct NewNoteScreen: View {
    @Environment(\.dismiss) private var dismiss
    private let note: Note
    private let services: AppServices
    private let startWithPhoto: Bool

    public init(note: Note, services: AppServices, startWithPhoto: Bool = false) {
        self.note = note
        self.services = services
        self.startWithPhoto = startWithPhoto
    }

    public var body: some View {
        NavigationStack {
            NoteEditorView(
                note: note,
                services: services,
                isNew: true,
                autofocus: !startWithPhoto,
                startWithPhoto: startWithPhoto
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Terminé", bundle: .module)
                    }
                    .accessibilityIdentifier("note.done")
                }
            }
        }
    }
}
