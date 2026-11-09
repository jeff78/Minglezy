import SwiftUI

extension NoteEditorContent {
    /// La barre du haut de la note : annuler et rétablir pendant la saisie, les pièces jointes, puis le menu « … ».
    @ToolbarContentBuilder
    var editorToolbar: some ToolbarContent {
        // Pendant la saisie, annuler et rétablir en haut, comme dans Notes (D134).
        if model.controller.isEditing {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    model.controller.undo()
                } label: {
                    Label {
                        Text("Annuler", bundle: .module)
                    } icon: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                }
                .disabled(!model.controller.canUndo)
                .accessibilityIdentifier("note.undo")
                Button {
                    model.controller.redo()
                } label: {
                    Label {
                        Text("Rétablir", bundle: .module)
                    } icon: {
                        Image(systemName: "arrow.uturn.forward")
                    }
                }
                .disabled(!model.controller.canRedo)
                .accessibilityIdentifier("note.redo")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
        }
        ToolbarItem(placement: .topBarTrailing) {
            // Les fichiers ajoutés à une note verrouillée sont chiffrés avec elle (D129).
            if !isReadOnly { attachmentMenu }
        }
        ToolbarItem(placement: .topBarTrailing) { actionsMenu }
    }
}
