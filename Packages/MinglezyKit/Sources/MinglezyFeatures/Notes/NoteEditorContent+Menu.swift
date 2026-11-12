import MinglezyCore
import SwiftUI

extension NoteEditorContent {
    /// Le menu « … » de la note : épingler, partager, verrouiller, dupliquer, exporter, ranger, supprimer.
    var actionsMenu: some View {
        Menu {
            Button {
                model.setFavorite(!model.isFavorite)
            } label: {
                Label {
                    model.isFavorite ? Text("Désépingler", bundle: .module) : Text("Épingler", bundle: .module)
                } icon: {
                    Image(systemName: model.isFavorite ? "pin.slash" : "pin")
                }
            }
            .accessibilityIdentifier("note.menu.pin")
            shareMenuButton
            invitationLinkMenuButton
            activityMenuButton
            // Une note partagée, reçue ou à soi, ne se verrouille pas : les autres ne pourraient plus la lire (D113, D147).
            if share == nil || model.isLocked { lockButtons }
            // Dupliquer copierait le contenu ailleurs : pas pour une note verrouillée.
            if !model.isLocked {
                Button {
                    Task {
                        if await model.duplicate() != nil { duplicates += 1 }
                    }
                } label: {
                    Label {
                        Text("Dupliquer", bundle: .module)
                    } icon: {
                        Image(systemName: "plus.square.on.square")
                    }
                }
                .accessibilityIdentifier("note.menu.duplicate")
            }
            exportMenu
            Button {
                showSpacePicker = true
            } label: {
                Label {
                    Text("Ranger dans", bundle: .module)
                } icon: {
                    Image(systemName: "folder")
                }
            }
            // Une case déjà liée à une tâche vivante propose d'ouvrir cette tâche (D60).
            if !model.isLocked, let linkedTask {
                Button {
                    openedTask = linkedTask
                } label: {
                    Label {
                        Text("Voir la tâche liée", bundle: .module)
                    } icon: {
                        Image(systemName: "link")
                    }
                }
                .accessibilityIdentifier("note.menu.linkedTask")
            }
            deleteMenuButton
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel(Text("Plus d'actions", bundle: .module))
    }
}
