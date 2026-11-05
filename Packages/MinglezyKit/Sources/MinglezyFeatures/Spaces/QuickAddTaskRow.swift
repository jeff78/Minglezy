import MinglezyCore
import SwiftUI

/// Une ligne en fin de liste pour ajouter des tâches à la suite, sans ouvrir l'éditeur : on écrit, on valide,
/// la tâche est créée là où l'on regarde et le clavier reste ouvert pour la suivante (une liste de courses, par exemple).
///
/// Dans un dossier, elle y est rangée. Dans l'onglet Tâches, elle reçoit le dossier choisi par les puces, et dans
/// le calendrier le jour touché : sinon elle disparaîtrait de ce qu'on regarde dès sa création (D59).
struct QuickAddTaskRow: View {
    var spaceId: UUID?
    var dueAt: Date?
    var identifier = "space.quickAdd"
    let services: AppServices

    @State private var title = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityHidden(true)
            TextField(text: $title) {
                Text("Ajouter une tâche", bundle: .module)
            }
            .focused($isFocused)
            .submitLabel(.next)
            .onSubmit(add)
            .accessibilityIdentifier(identifier)
        }
    }

    private func add() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // Une ligne vide ferme le clavier : c'est la façon de finir la liste.
        guard !trimmed.isEmpty else {
            title = ""
            return
        }
        let task = TaskItem(title: trimmed, dueAt: dueAt, spaceId: spaceId)
        title = ""
        isFocused = true
        Task { try? await services.tasks.save(task) }
    }
}
