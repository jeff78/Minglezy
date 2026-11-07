import MinglezyCore
import SwiftUI

/// Ce qui se trouve sous le titre d'une note : son espace et ses tâches.
extension NoteEditorContent {
    /// La tâche liée à la case où se trouve le curseur, si elle existe encore.
    var linkedTask: TaskItem? {
        guard let id = model.controller.caretLinkedTaskId else { return nil }
        return model.noteTasks.first { $0.id == id }
    }

    /// Sous le titre : l'espace de la note, un toucher pour la ranger ailleurs, et ses tâches quand elle en a.
    var spaceButton: some View {
        HStack(spacing: 8) {
            Button {
                showSpacePicker = true
            } label: {
                Label {
                    if let space {
                        Text(space.name)
                    } else {
                        Text("Sans dossier", bundle: .module)
                    }
                } icon: {
                    Image(systemName: space == nil ? "tray" : "folder")
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .accessibilityIdentifier("note.space")

            shareButton

            if !model.noteTasks.isEmpty {
                tasksButton
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Le nombre de tâches ouvertes qui viennent de la note, un toucher pour les voir.
    var tasksButton: some View {
        let open = model.noteTasks.filter { $0.status == .todo }.count
        return Button {
            showsNoteTasks = true
        } label: {
            Label {
                if let summary = SpaceCountText.summary(notes: 0, tasks: open) {
                    Text(summary)
                } else {
                    Text("Tâches faites", bundle: .module)
                }
            } icon: {
                Image(systemName: "checklist")
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .accessibilityIdentifier("note.tasks")
    }
}
