import MinglezyCore
import SwiftUI

/// Les fenêtres et le voile d'une note qu'on verrouille (décisions D94 à D98) : le mot de passe, la proposition d'utiliser Face ID ou
/// Touch ID, le refus quand la note contient des tâches, et le voile du sélecteur d'applications.
struct NoteLockPresentations: ViewModifier {
    let services: AppServices
    let model: NoteEditorModel
    @Binding var prompt: NoteLockPasswordSheet.Mode?
    @Binding var showsBlocked: Bool
    @Binding var offersBiometrics: Bool
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .sheet(item: $prompt) { mode in
                NoteLockPasswordSheet(mode: mode, services: services) {
                    if let key = services.noteLock.key { model.lock(with: key) }
                    // Le premier mot de passe vient d'être créé : on propose Face ID ou Touch ID, une fois la feuille refermée.
                    if mode == .create, services.noteLock.biometryKind != .none {
                        Task {
                            try? await Task.sleep(for: .milliseconds(600))
                            offersBiometrics = true
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .alert(Text("Utiliser \(services.noteLock.biometryKind.name) ?", bundle: .module), isPresented: $offersBiometrics) {
                Button {
                    try? services.noteLock.enableBiometricUnlock()
                } label: {
                    Text("Utiliser \(services.noteLock.biometryKind.name)", bundle: .module)
                }
                .accessibilityIdentifier("lock.biometrics.use")
                Button(role: .cancel) {
                } label: {
                    Text("Pas maintenant", bundle: .module)
                }
            } message: {
                Text("Tu pourras ouvrir tes notes verrouillées sans taper ton mot de passe.", bundle: .module)
            }
            .alert(Text("Cette note contient des tâches", bundle: .module), isPresented: $showsBlocked) {
                Button {
                } label: {
                    Text("OK", bundle: .module)
                }
            } message: {
                Text("Retire leur lien pour la verrouiller.", bundle: .module)
            }
            .overlay {
                // Le sélecteur d'applications garde une image de l'écran : une note ouverte ne doit pas y rester lisible.
                if model.isLocked && scenePhase != .active {
                    Rectangle().fill(.background).ignoresSafeArea()
                }
            }
    }
}
