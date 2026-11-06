import MinglezyCore
import MinglezyUI
import SwiftUI

/// Ce qu'on voit d'une note verrouillée tant qu'elle n'est pas ouverte : son titre, un cadenas, et de quoi la déverrouiller.
struct LockedNoteView: View {
    let note: Note
    let services: AppServices
    let onOpen: (UnlockedNote) -> Void

    @State private var prompt: NoteLockPasswordSheet.Mode?
    @State private var didAutoPrompt = false
    @State private var showsForeignNote = false
    @State private var showsPasswordMissing = false

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "lock.fill")
                .font(.system(size: 44))
                .foregroundStyle(.readableSecondary)
                .accessibilityHidden(true)
            if let title = note.suggestedTitle {
                Text(title)
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
            }
            Text("Cette note est verrouillée.", bundle: .module)
                .foregroundStyle(.readableSecondary)
            Button {
                Task { await askPassword() }
            } label: {
                Text("Déverrouiller", bundle: .module)
                    .padding(.horizontal, 12)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("lock.unlock")
            Spacer()
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
        .sheet(item: $prompt) { mode in
            NoteLockPasswordSheet(mode: mode, services: services) { open() }
                .presentationDetents([.medium, .large])
        }
        .alert(Text("Cette note ne peut pas s'ouvrir ici", bundle: .module), isPresented: $showsForeignNote) {
            Button {
            } label: {
                Text("OK", bundle: .module)
            }
        } message: {
            Text("Elle a été verrouillée avec un autre mot de passe.", bundle: .module)
        }
        .alert(Text("Le mot de passe n'est pas encore arrivé", bundle: .module), isPresented: $showsPasswordMissing) {
            Button {
            } label: {
                Text("OK", bundle: .module)
            }
        } message: {
            Text(
                "Cette note a été verrouillée sur un autre appareil. Vérifie que la synchronisation iCloud est active, puis essaie encore.",
                bundle: .module
            )
        }
        .task {
            guard !didAutoPrompt else { return }
            didAutoPrompt = true
            // Les notes sont peut-être déjà déverrouillées : on ouvre sans rien demander.
            if services.noteLock.key(opening: note) != nil, open() { return }
            await askPassword()
        }
    }

    @discardableResult
    private func open() -> Bool {
        guard let key = services.noteLock.key(opening: note), let unlocked = UnlockedNote(sealed: note, key: key) else {
            showsForeignNote = true
            return false
        }
        onOpen(unlocked)
        return true
    }

    private func askPassword() async {
        // Une note verrouillée sur un autre appareil : son mot de passe arrive par iCloud (décision D97). S'il n'est pas encore là,
        // en créer un ici ne l'ouvrirait pas.
        if (try? await services.noteLock.hasPassword()) == true {
            prompt = .enter
        } else {
            showsPasswordMissing = true
        }
    }
}
