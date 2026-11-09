import MinglezyCore
import SwiftUI

/// Ce qui se trouve sous le titre d'une note : son espace et ses tâches.
extension NoteEditorContent {
    /// La tâche liée à la case où se trouve le curseur, si elle existe encore.
    var linkedTask: TaskItem? {
        guard let id = model.controller.caretLinkedTaskId else { return nil }
        return model.noteTasks.first { $0.id == id }
    }

    /// Sous le titre, une ligne discrète comme dans Notes : le dossier de la note, son partage et ses tâches, seulement
    /// quand il y a quelque chose à dire (D134). Une note sans dossier n'affiche rien, « Ranger dans » reste dans le menu.
    @ViewBuilder
    var spaceButton: some View {
        if space != nil || share != nil || !model.noteTasks.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { headerItems }
                VStack(alignment: .leading, spacing: 4) { headerItems }
            }
            .font(.footnote)
            .buttonStyle(.borderless)
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var headerItems: some View {
        if let space {
            Button {
                showSpacePicker = true
            } label: {
                Label {
                    Text(space.name)
                } icon: {
                    Image(systemName: "folder")
                }
            }
            .accessibilityIdentifier("note.space")
        }
        shareButton
        if !model.noteTasks.isEmpty {
            tasksButton
        }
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
        .accessibilityIdentifier("note.tasks")
    }
}
