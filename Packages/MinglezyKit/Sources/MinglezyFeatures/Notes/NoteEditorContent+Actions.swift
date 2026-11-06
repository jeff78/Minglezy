import MinglezyCore
import SwiftUI
import UIKit

/// Les actions de la note qui touchent aux tâches et aux fonctions Plus.
extension NoteEditorContent {
    /// Repère les tâches de la note avec l'IA. Réservé à Minglezy Plus.
    func extractTasks() {
        Task {
            guard await services.entitlements.isPlusActive() else {
                showsPaywall = true
                return
            }
            guard let snapshot = await model.persistedSnapshot() else { return }
            extractionNote = snapshot
        }
    }

    /// Crée une tâche avec le texte de la case à cocher où se trouve le curseur.
    func convertLine() {
        guard let text = model.controller.openCheckboxTextAtCaret() else { return }
        Task {
            guard let snapshot = await model.persistedSnapshot() else { return }
            convertsALine = true
            convertedTask = TaskItem(title: text, spaceId: snapshot.spaceId, sourceNoteId: snapshot.id)
        }
    }
}
