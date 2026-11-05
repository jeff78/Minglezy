import MinglezyCore
import SwiftUI

/// Une ligne en fin de liste pour ajouter des tâches à la suite, sans ouvrir l'éditeur : on écrit, on valide,
/// la tâche est rangée dans le dossier et le clavier reste ouvert pour la suivante (une liste de courses, par exemple).
struct QuickAddTaskRow: View {
    let spaceId: UUID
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
            .accessibilityIdentifier("space.quickAdd")
        }
    }

    private func add() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        // Une ligne vide ferme le clavier : c'est la façon de finir la liste.
        guard !trimmed.isEmpty else {
            title = ""
            return
        }
        let task = TaskItem(title: trimmed, spaceId: spaceId)
        title = ""
        isFocused = true
        Task { try? await services.tasks.save(task) }
    }
}
