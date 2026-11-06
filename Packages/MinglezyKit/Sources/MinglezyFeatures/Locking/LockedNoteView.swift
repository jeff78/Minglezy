import CryptoKit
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
            NoteLockPasswordSheet(mode: mode, services: services) { key in open(with: key) }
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
        .task {
            guard !didAutoPrompt else { return }
            didAutoPrompt = true
            // Les notes sont peut-être déjà déverrouillées : on ouvre sans rien demander.
            if let key = services.noteLock.key, open(with: key) { return }
            await askPassword()
        }
    }

    @discardableResult
    private func open(with key: SymmetricKey) -> Bool {
        guard let unlocked = UnlockedNote(sealed: note, key: key) else {
            showsForeignNote = true
            return false
        }
        onOpen(unlocked)
        return true
    }

    private func askPassword() async {
        // Une note verrouillée sans mot de passe sur cet appareil arrive par iCloud. Elle s'ouvrira avec le jalon 2 de la sixième
        // liste, qui partage le mot de passe entre les appareils (décision D95). D'ici là, créer un mot de passe ne l'ouvrirait pas.
        if (try? await services.noteLock.hasPassword()) == true {
            prompt = .enter
        } else {
            showsForeignNote = true
        }
    }
}

extension NoteLockPasswordSheet.Mode: Identifiable {
    var id: Int { self == .create ? 0 : 1 }
}
