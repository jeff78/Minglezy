import MinglezyCore
import Observation
import SwiftUI

/// Le choix de plusieurs éléments (tâches, notes, dossiers) pour les supprimer d'un coup (D110, D111). Une vue le garde, et
/// l'écran dont la barre d'outils est concernée le lui passe : l'onglet Tâches le partage entre la liste et le calendrier.
@MainActor
@Observable
final class SelectionModel {
    var isSelecting = false
    var selection = Set<UUID>()
    /// Ce qu'on voit à l'écran, dans l'ordre. Ce qui n'est plus visible (un autre jour, une autre liste) n'est jamais supprimé.
    var visibleIds: [UUID] = []

    /// Les éléments choisis et encore visibles.
    var chosen: [UUID] { visibleIds.filter { selection.contains($0) } }

    var allAreChosen: Bool { !visibleIds.isEmpty && chosen.count == visibleIds.count }

    func start() {
        selection = []
        isSelecting = true
        // Le clavier d'une ligne d'ajout cacherait les boutons du bas.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    func stop() {
        isSelecting = false
        selection = []
    }

    func toggle(_ id: UUID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    func toggleAll() {
        selection = allAreChosen ? [] : Set(visibleIds)
    }
}

private struct HidesTaskCheckboxKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Vrai dans une ligne qu'on choisit : le rond du mode de choix prend la place de la case à cocher d'une tâche.
    var hidesTaskCheckbox: Bool {
        get { self[HidesTaskCheckboxKey.self] }
        set { self[HidesTaskCheckboxKey.self] = newValue }
    }
}

private struct SelectableRow: ViewModifier {
    let id: UUID
    let model: SelectionModel

    func body(content: Content) -> some View {
        let isChosen = model.selection.contains(id)
        HStack(spacing: 12) {
            Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isChosen ? Color.accentColor : Color.secondary)
            content.environment(\.hidesTaskCheckbox, true)
        }
        // Toute la largeur de la ligne : une ligne de dossier ou de note s'arrête sinon après son texte.
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        // Un bouton transparent posé sur toute la ligne reçoit le toucher : toucher n'importe où la coche ou la décoche. Le contenu
        // dessous ne reçoit plus rien (ses propres boutons, ses liens).
        .overlay {
            Button {
                model.toggle(id)
            } label: {
                Rectangle().fill(Color.clear).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("select.row.\(id.uuidString)")
    }
}

extension View {
    /// Une ligne en mode sélection : un rond à gauche, et toucher la ligne la coche ou la décoche.
    func selectable(_ id: UUID, in model: SelectionModel) -> some View {
        modifier(SelectableRow(id: id, model: model))
    }
}

/// Les boutons de la barre d'outils quand on choisit : « Tout sélectionner » à gauche, « OK » à droite, la corbeille en bas.
/// `prefix` (« tasks », « spaces ») donne leurs identifiants aux tests d'interface : `tasks.selection.all`, `.done`, `.delete`.
struct SelectionToolbar: ToolbarContent {
    let model: SelectionModel
    let prefix: String
    /// Supprime les éléments choisis : appelé avec leurs identifiants, puis le mode de choix se ferme.
    let onDelete: ([UUID]) async -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                model.toggleAll()
            } label: {
                model.allAreChosen ? Text("Tout désélectionner", bundle: .module) : Text("Tout sélectionner", bundle: .module)
            }
            .accessibilityIdentifier("\(prefix).selection.all")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                model.stop()
            } label: {
                Text("OK", bundle: .module)
            }
            .accessibilityIdentifier("\(prefix).selection.done")
        }
        ToolbarItem(placement: .bottomBar) {
            Button(role: .destructive) {
                let ids = model.chosen
                Task {
                    await onDelete(ids)
                    model.stop()
                }
            } label: {
                Label {
                    model.chosen.isEmpty
                        ? Text("Supprimer", bundle: .module)
                        : Text("Supprimer (\(model.chosen.count))", bundle: .module)
                } icon: {
                    Image(systemName: "trash")
                }
            }
            .disabled(model.chosen.isEmpty)
            .accessibilityIdentifier("\(prefix).selection.delete")
        }
    }
}
