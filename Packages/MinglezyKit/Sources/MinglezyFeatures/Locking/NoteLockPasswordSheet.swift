import CryptoKit
import MinglezyCore
import MinglezyUI
import SwiftUI

/// Demande le mot de passe des notes verrouillées, ou le crée la première fois (décision D94).
struct NoteLockPasswordSheet: View {
    enum Mode {
        case create
        case enter
    }

    let mode: Mode
    let services: AppServices
    /// Appelé avec la clé des notes une fois le mot de passe accepté.
    let onUnlocked: (SymmetricKey) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirmation = ""
    @State private var error: Text?
    @State private var isWorking = false
    @FocusState private var focus: Field?

    private enum Field { case password, confirmation }

    private var minimum: Int { NoteLockService.minimumPasswordLength }

    private var canSubmit: Bool {
        !isWorking && (mode == .enter ? !password.isEmpty : password.count >= minimum && !confirmation.isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField(text: $password, prompt: Text("Mot de passe", bundle: .module)) { EmptyView() }
                        .textContentType(mode == .create ? .newPassword : .password)
                        .focused($focus, equals: .password)
                        .submitLabel(mode == .create ? .next : .go)
                        .onSubmit { mode == .create ? (focus = .confirmation) : submit() }
                        .accessibilityIdentifier("lock.password")
                    if mode == .create {
                        SecureField(text: $confirmation, prompt: Text("Confirme le mot de passe", bundle: .module)) { EmptyView() }
                            .textContentType(.newPassword)
                            .focused($focus, equals: .confirmation)
                            .submitLabel(.go)
                            .onSubmit(submit)
                            .accessibilityIdentifier("lock.confirmation")
                    }
                } header: {
                    header
                } footer: {
                    if let error {
                        error.foregroundStyle(.red)
                    } else if mode == .create {
                        Text("Au moins \(minimum) caractères.", bundle: .module)
                    }
                }
            }
            .navigationTitle(Text(mode == .create ? "Crée un mot de passe" : "Mot de passe", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Annuler", bundle: .module)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: submit) {
                        Text(mode == .create ? "Créer" : "Ouvrir", bundle: .module)
                    }
                    .disabled(!canSubmit)
                    .accessibilityIdentifier("lock.submit")
                }
            }
            .interactiveDismissDisabled(isWorking)
            .onAppear { focus = .password }
        }
    }

    @ViewBuilder
    private var header: some View {
        if mode == .create {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ce mot de passe protège toutes tes notes verrouillées.", bundle: .module)
                Text("Si tu l'oublies, tes notes verrouillées resteront illisibles pour toujours.", bundle: .module)
                Text("Le titre d'une note verrouillée reste visible. Ne mets rien de sensible dedans.", bundle: .module)
            }
            .textCase(nil)
            .font(.subheadline)
            .foregroundStyle(.readableSecondary)
            .padding(.bottom, 8)
        }
    }

    private func submit() {
        guard canSubmit else { return }
        if mode == .create, password != confirmation {
            error = Text("Les deux mots de passe sont différents.", bundle: .module)
            return
        }
        error = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                if mode == .create {
                    try await services.noteLock.createPassword(password)
                } else {
                    try await services.noteLock.unlock(password: password)
                }
                guard let key = services.noteLock.key else { return }
                password = ""
                confirmation = ""
                onUnlocked(key)
                dismiss()
            } catch NoteLockService.Failure.wrongPassword {
                error = Text("Ce mot de passe est incorrect.", bundle: .module)
                password = ""
                focus = .password
            } catch {
                self.error = Text("Le mot de passe n'a pas pu être vérifié. Essaie encore.", bundle: .module)
            }
        }
    }
}
