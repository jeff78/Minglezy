import MinglezyCore
import MinglezyUI
import SwiftUI

/// Ce que montre une liste intelligente de tâches : un chemin de navigation vers elle.
struct SmartTaskListRoute: Hashable {
    let id: UUID
}

/// Une liste intelligente de tâches (D128) : les tâches qui répondent aux critères enregistrés, mises à jour toutes seules.
/// Changer ses critères est réservé à Minglezy Plus. L'ouvrir, la renommer et la supprimer restent libres.
struct SmartTaskListView: View {
    let services: AppServices
    let listId: UUID

    @State private var model = TaskListModel()
    @State private var origins = OriginTitleModel()
    @State private var list: SmartTaskList?
    @State private var editing: TaskEditing?
    @State private var moving: MoveTarget?
    @State private var showsCriteria = false
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmingDelete = false
    @State private var plusGate = PlusGate()
    @Environment(\.dismiss) private var dismiss

    /// La tâche ouverte dans la feuille.
    struct TaskEditing: Identifiable {
        let task: TaskItem
        var id: UUID { task.id }
    }

    var body: some View {
        let filter = list?.filter ?? TaskFilter()
        let tasks = filter.apply(to: model.lists.open + model.lists.done, tree: model.tree)
        Group {
            if !model.hasLoaded || list == nil {
                // Une vue vide n'exécuterait jamais le chargement : on garde toujours un contenu.
                Color.clear
            } else if tasks.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Aucune tâche pour l'instant", bundle: .module)
                    } icon: {
                        Image(systemName: "line.3.horizontal.decrease.circle")
                    }
                } description: {
                    Text("Les tâches qui répondent aux critères de cette liste apparaîtront ici.", bundle: .module)
                }
                .scrollsWhenTooTall()
            } else {
                List {
                    ForEach(tasks) { task in
                        TaskRow(
                            task: task,
                            originTitle: origins.title(for: task),
                            onToggle: { Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) } },
                            onOpen: { editing = TaskEditing(task: task) }
                        )
                        .taskActions(task, services: services, moving: $moving)
                    }
                }
                .accessibilityIdentifier("smarttasklist.tasks")
            }
        }
        .navigationTitle(Text(verbatim: list?.name ?? ""))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        // Changer les critères est une fonction Plus. Ouvrir la liste reste libre.
                        plusGate.perform(.smartTaskFilters, entitlements: services.entitlements) { showsCriteria = true }
                    } label: {
                        Label {
                            Text("Modifier les critères", bundle: .module)
                        } icon: {
                            Image(systemName: "slider.horizontal.3")
                        }
                    }
                    .accessibilityIdentifier("smarttasklist.criteria")
                    Button {
                        newName = list?.name ?? ""
                        renaming = true
                    } label: {
                        Label {
                            Text("Renommer", bundle: .module)
                        } icon: {
                            Image(systemName: "pencil")
                        }
                    }
                    .accessibilityIdentifier("smarttasklist.rename")
                    Button(role: .destructive) {
                        confirmingDelete = true
                    } label: {
                        Label {
                            Text("Supprimer la liste", bundle: .module)
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                    .accessibilityIdentifier("smarttasklist.delete")
                } label: {
                    Image(systemName: "ellipsis")
                }
                .accessibilityLabel(Text("Options", bundle: .module))
                .accessibilityIdentifier("smarttasklist.options")
            }
        }
        .task { await model.observe(services.tasks) }
        .task { await model.observeSpaces(services.spaces) }
        .task { await origins.observe(services.notes) }
        .task { await observeList() }
        .plusGated(by: plusGate, services: services)
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { target in
            TaskEditorScreen(task: target.task, services: services, isNew: false)
        }
        .sheet(isPresented: $showsCriteria) {
            SmartTaskListSheet(services: services, existing: list)
        }
        .alert(Text("Renommer la liste", bundle: .module), isPresented: $renaming) {
            TextField(text: $newName) { Text("Nom", bundle: .module) }
            Button {
                rename()
            } label: {
                Text("Renommer", bundle: .module)
            }
            Button(role: .cancel) {} label: { Text("Annuler", bundle: .module) }
        }
        .confirmationDialog(
            Text("Supprimer cette liste ?", bundle: .module),
            isPresented: $confirmingDelete,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                Task {
                    try? await services.smartTaskLists.delete(id: listId)
                    dismiss()
                }
            } label: {
                Text("Supprimer", bundle: .module)
            }
        } message: {
            Text("Tes tâches ne sont pas touchées.", bundle: .module)
        }
    }

    private func observeList() async {
        do {
            for try await lists in services.smartTaskLists.observeAll() {
                guard let found = lists.first(where: { $0.id == listId }) else {
                    // Supprimée (ici ou sur un autre appareil) : il n'y a plus rien à montrer.
                    if list != nil { dismiss() }
                    continue
                }
                list = found
            }
        } catch {}
    }

    private func rename() {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var renamed = list, !trimmed.isEmpty else { return }
        renamed.name = trimmed
        list = renamed
        Task { try? await services.smartTaskLists.save(renamed) }
    }
}
