import MinglezyCore
import SwiftUI

extension SpacesView {
    // MARK: - Barre du haut

    /// La corbeille, dernière ligne des dossiers, comme « Suppressions récentes » dans Notes (D132).
    var trashLink: some View {
        NavigationLink(value: TrashRoute()) {
            Label {
                Text("Suppressions récentes", bundle: .module)
            } icon: {
                Image(systemName: "trash")
                    .foregroundStyle(Color.accentColor)
            }
        }
        .accessibilityIdentifier("spaces.trash")
    }

    @ToolbarContentBuilder
    var normalToolbar: some ToolbarContent {
        // Deux boutons, comme dans Notes : le menu « … », puis le nouveau dossier.
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Button {
                    // Créer un dossier intelligent est une fonction Plus. Ceux qui existent déjà restent ouverts sans abonnement.
                    plusGate.perform(.smartFolders, entitlements: services.entitlements) { showsSmartFolderCreation = true }
                } label: {
                    Label {
                        Text("Nouveau dossier intelligent", bundle: .module)
                    } icon: {
                        Image(systemName: "folder.badge.gearshape")
                    }
                }
                .accessibilityIdentifier("spaces.newSmartFolder")
                Button {
                    selecting.start()
                } label: {
                    Label {
                        Text("Sélectionner", bundle: .module)
                    } icon: {
                        Image(systemName: "checkmark.circle")
                    }
                }
                .accessibilityIdentifier("spaces.select")
                Divider()
                sortMenu
                SettingsMenuButton(isPresented: $showsSettings)
            } label: {
                Label {
                    Text("Options", bundle: .module)
                } icon: {
                    Image(systemName: "ellipsis")
                }
            }
            .accessibilityIdentifier("spaces.options")
        }
        ToolbarSpacer(.fixed, placement: .topBarTrailing)
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                editing = SpaceEditing(space: Space(name: ""), isNew: true)
            } label: {
                Label {
                    Text("Nouveau dossier", bundle: .module)
                } icon: {
                    Image(systemName: "folder.badge.plus")
                }
            }
            .accessibilityIdentifier("create.folder")
        }
    }

    /// Les dossiers épinglés, en tête. Ils restent aussi à leur place dans la liste des dossiers, qui garde son rangement.
    /// Les mêmes choix que pour les notes : le critère, puis le sens.
    @ViewBuilder
    var sortMenu: some View {
        Picker(selection: Binding(get: { sort.key }, set: { sort = SpaceSort(key: $0) })) {
            Text("Date de modification", bundle: .module).tag(SpaceSort.Key.modified)
            Text("Date de création", bundle: .module).tag(SpaceSort.Key.created)
            Text("Nom", bundle: .module).tag(SpaceSort.Key.name)
        } label: {
            Text("Trier par", bundle: .module)
        }
        .accessibilityIdentifier("spaces.sort.key")
        Picker(selection: Binding(get: { sort.ascending }, set: { sort.ascending = $0 })) {
            if sort.key == .name {
                Text("De A à Z", bundle: .module).tag(true)
                Text("De Z à A", bundle: .module).tag(false)
            } else {
                Text("Du plus récent", bundle: .module).tag(false)
                Text("Du plus ancien", bundle: .module).tag(true)
            }
        } label: {
            Text("Ordre", bundle: .module)
        }
        .accessibilityIdentifier("spaces.sort.order")
    }
}
