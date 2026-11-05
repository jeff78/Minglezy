import MinglezyCore
import PhotosUI
import SwiftUI
import UIKit

/// Les actions de la note qui touchent aux tâches, aux photos et aux fonctions Plus.
extension NoteEditorView {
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

    /// Scanne un document et l'ajoute à la note. Réservé à Minglezy Plus.
    func scanDocument() {
        Task {
            guard await services.entitlements.isPlusActive() else {
                showsPaywall = true
                return
            }
            showsScanner = true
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

    func addPhoto(_ item: PhotosPickerItem) async {
        defer { photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        await insertPhoto(data: data)
    }

    func insertPhoto(data: Data) async {
        guard let id = await model.addImage(data),
            let stored = services.attachments.data(for: id),
            let image = UIImage(data: stored)
        else { return }
        model.controller.insertImage(id: id, image: image)
    }
}
