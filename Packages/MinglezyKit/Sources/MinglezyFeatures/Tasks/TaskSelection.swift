import MinglezyCore
import Observation
import SwiftUI

/// Le choix de plusieurs tâches pour les supprimer d'un coup (D110). Partagé par la liste et le calendrier de l'onglet Tâches :
/// la barre d'outils est celle de l'onglet, mais les tâches visibles sont celles de la vue affichée.
@MainActor
@Observable
final class TaskSelectionModel {
    var isSelecting = false
    var selection = Set<UUID>()
    /// Les tâches qu'on voit à l'écran, dans l'ordre. Ce qui n'est plus visible (un autre jour, une autre liste) n'est jamais supprimé.
    var visibleIds: [UUID] = []

    /// Les tâches choisies et encore visibles.
    var chosen: [UUID] { visibleIds.filter { selection.contains($0) } }

    var allAreChosen: Bool { !visibleIds.isEmpty && chosen.count == visibleIds.count }

    func start() {
        selection = []
        isSelecting = true
        // Le clavier de la ligne d'ajout cacherait les boutons du bas.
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
    /// Vrai dans une ligne qu'on choisit : le rond du mode de choix prend la place de la case à cocher de la tâche.
    var hidesTaskCheckbox: Bool {
        get { self[HidesTaskCheckboxKey.self] }
        set { self[HidesTaskCheckboxKey.self] = newValue }
    }
}

private struct SelectableTaskRow: ViewModifier {
    let id: UUID
    let model: TaskSelectionModel

    func body(content: Content) -> some View {
        let isChosen = model.selection.contains(id)
        HStack(spacing: 12) {
            Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isChosen ? Color.accentColor : Color.secondary)
            // La ligne ne reçoit plus les touchers : toucher n'importe où la coche ou la décoche.
            content.environment(\.hidesTaskCheckbox, true).allowsHitTesting(false)
        }
        .contentShape(Rectangle())
        .onTapGesture { model.toggle(id) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("tasks.select.\(id.uuidString)")
    }
}

extension View {
    /// Une ligne de tâche en mode sélection : un rond à gauche, et toucher la ligne la coche ou la décoche.
    func selectableTask(_ id: UUID, in model: TaskSelectionModel) -> some View {
        modifier(SelectableTaskRow(id: id, model: model))
    }
}

/// Les boutons de la barre d'outils quand on choisit des tâches.
struct TaskSelectionToolbar: ToolbarContent {
    let model: TaskSelectionModel
    let services: AppServices

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                model.toggleAll()
            } label: {
                model.allAreChosen ? Text("Tout désélectionner", bundle: .module) : Text("Tout sélectionner", bundle: .module)
            }
            .accessibilityIdentifier("tasks.selection.all")
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                model.stop()
            } label: {
                Text("OK", bundle: .module)
            }
            .accessibilityIdentifier("tasks.selection.done")
        }
        ToolbarItem(placement: .bottomBar) {
            Button(role: .destructive) {
                let ids = model.chosen
                Task {
                    try? await services.tasks.trash(ids: ids)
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
            .accessibilityIdentifier("tasks.selection.delete")
        }
    }
}
