import MinglezyCore
import MinglezyUI
import SwiftUI

/// Demande le mot de passe des notes verrouillées, le crée la première fois, le change ou en crée un nouveau (décisions D94 et D97).
struct NoteLockPasswordSheet: View {
    enum Mode: Identifiable {
        /// Le premier mot de passe.
        case create
        /// Le mot de passe pour ouvrir.
        case enter
        /// Un nouveau mot de passe à la place de l'actuel, qu'il faut donner.
        case change
        /// Un mot de passe oublié : un nouveau, pour les notes verrouillées à partir de maintenant.
        case reset

        var id: Self { self }

        var asksCurrent: Bool { self == .enter || self == .change }
        var asksNew: Bool { self != .enter }
    }

    let mode: Mode
    let services: AppServices
    /// Appelé une fois le mot de passe accepté. Les clés sont alors dans `services.noteLock`.
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var current = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var error: Text?
    @State private var isWorking = false
    @FocusState private var focus: Field?

    private enum Field { case current, password, confirmation }

    private var minimum: Int { NoteLockService.minimumPasswordLength }

    private var canSubmit: Bool {
        guard !isWorking else { return false }
        if mode.asksCurrent, current.isEmpty { return false }
        if mode.asksNew { return password.count >= minimum && !confirmation.isEmpty }
        return true
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if mode.asksCurrent {
                        SecureField(text: $current, prompt: Text("Mot de passe", bundle: .module)) { EmptyView() }
                            .textContentType(.password)
                            .focused($focus, equals: .current)
                            .submitLabel(mode.asksNew ? .next : .go)
                            .onSubmit { mode.asksNew ? (focus = .password) : submit() }
                            .accessibilityIdentifier("lock.password")
                    }
                    if mode.asksNew {
                        SecureField(text: $password, prompt: Text(newPrompt, bundle: .module)) { EmptyView() }
                            .textContentType(.newPassword)
                            .focused($focus, equals: .password)
                            .submitLabel(.next)
                            .onSubmit { focus = .confirmation }
                            .accessibilityIdentifier(mode.asksCurrent ? "lock.newPassword" : "lock.password")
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
                    } else if mode.asksNew {
                        Text("Au moins \(minimum) caractères.", bundle: .module)
                    }
                }
            }
            .navigationTitle(title)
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
                    Button(action: submit) { submitLabel }
                        .disabled(!canSubmit)
                        .accessibilityIdentifier("lock.submit")
                }
            }
            .interactiveDismissDisabled(isWorking)
            .onAppear { focus = mode.asksCurrent ? .current : .password }
        }
    }

    private var newPrompt: LocalizedStringKey {
        mode == .change ? "Nouveau mot de passe" : "Mot de passe"
    }

    private var title: Text {
        switch mode {
        case .create: Text("Crée un mot de passe", bundle: .module)
        case .enter: Text("Mot de passe", bundle: .module)
        case .change: Text("Changer le mot de passe", bundle: .module)
        case .reset: Text("Nouveau mot de passe", bundle: .module)
        }
    }

    private var submitLabel: Text {
        switch mode {
        case .create, .reset: Text("Créer", bundle: .module)
        case .enter: Text("Ouvrir", bundle: .module)
        case .change: Text("Changer", bundle: .module)
        }
    }

    @ViewBuilder
    private var header: some View {
        switch mode {
        case .create:
            VStack(alignment: .leading, spacing: 8) {
                Text("Ce mot de passe protège toutes tes notes verrouillées.", bundle: .module)
                Text("Si tu l'oublies, tes notes verrouillées resteront illisibles pour toujours.", bundle: .module)
                Text("Le titre d'une note verrouillée reste visible. Ne mets rien de sensible dedans.", bundle: .module)
            }
            .headerStyle()
        case .reset:
            VStack(alignment: .leading, spacing: 8) {
                Text("Ce mot de passe sert pour les notes que tu verrouilleras à partir de maintenant.", bundle: .module)
                Text(
                    "Les notes verrouillées avec l'ancien mot de passe resteront fermées. Tu pourras les ouvrir si tu le retrouves.",
                    bundle: .module
                )
            }
            .headerStyle()
        case .enter, .change:
            EmptyView()
        }
    }

    private func submit() {
        guard canSubmit else { return }
        if mode.asksNew, password != confirmation {
            error = Text("Les deux mots de passe sont différents.", bundle: .module)
            return
        }
        error = nil
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let lock = services.noteLock
                switch mode {
                case .create: try await lock.createPassword(password)
                case .enter: try await lock.unlock(password: current)
                case .change: try await lock.changePassword(current: current, to: password)
                case .reset: try await lock.resetPassword(to: password)
                }
                current = ""
                password = ""
                confirmation = ""
                onDone()
                dismiss()
            } catch NoteLockService.Failure.samePassword {
                error = Text("Choisis un mot de passe différent de l'actuel.", bundle: .module)
                password = ""
                confirmation = ""
                focus = .password
            } catch NoteLockService.Failure.wrongPassword {
                error = Text("Ce mot de passe est incorrect.", bundle: .module)
                current = ""
                focus = .current
            } catch {
                self.error = Text("Le mot de passe n'a pas pu être vérifié. Essaie encore.", bundle: .module)
            }
        }
    }
}

extension View {
    fileprivate func headerStyle() -> some View {
        textCase(nil)
            .font(.subheadline)
            .foregroundStyle(.readableSecondary)
            .padding(.bottom, 8)
    }
}
