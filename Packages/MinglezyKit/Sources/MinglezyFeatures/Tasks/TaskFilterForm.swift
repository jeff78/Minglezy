import MinglezyCore
import SwiftUI

/// Les critères d'une liste intelligente de tâches (D128) : l'état, la priorité, l'échéance, le dossier et quelques cases.
/// Les critères se cumulent : une tâche doit tous les remplir.
struct TaskFilterForm: View {
    @Binding var filter: TaskFilter
    let tree: SpaceTree

    var body: some View {
        Section {
            Picker(selection: $filter.state) {
                Text("Ouvertes", bundle: .module).tag(TaskFilter.State.open)
                Text("Terminées", bundle: .module).tag(TaskFilter.State.done)
                Text("Toutes", bundle: .module).tag(TaskFilter.State.all)
            } label: {
                Text("Tâches", bundle: .module)
            }
            .accessibilityIdentifier("taskfilter.state")
        }

        Section {
            priorityToggle(.high, title: Text("Haute", bundle: .module))
            priorityToggle(.medium, title: Text("Moyenne", bundle: .module))
            priorityToggle(.low, title: Text("Basse", bundle: .module))
            priorityToggle(.unset, title: Text("Aucune", bundle: .module))
        } header: {
            Text("Priorité", bundle: .module)
        } footer: {
            Text("Sans choix, toutes les priorités sont gardées.", bundle: .module)
        }

        Section {
            Picker(selection: $filter.due) {
                Text("Toutes", bundle: .module).tag(TaskFilter.Due?.none)
                Text("En retard", bundle: .module).tag(TaskFilter.Due?.some(.overdue))
                Text("Aujourd'hui", bundle: .module).tag(TaskFilter.Due?.some(.today))
                Text("Cette semaine", bundle: .module).tag(TaskFilter.Due?.some(.week))
                Text("Sans date", bundle: .module).tag(TaskFilter.Due?.some(TaskFilter.Due.none))
            } label: {
                Text("Échéance", bundle: .module)
            }
            .accessibilityIdentifier("taskfilter.due")
        } header: {
            Text("Date", bundle: .module)
        }

        Section {
            Picker(selection: $filter.spaceId) {
                Text("Tous les dossiers", bundle: .module).tag(UUID?.none)
                ForEach(tree.flattened, id: \.space.id) { entry in
                    Text(verbatim: (entry.depth > 0 ? "   " : "") + entry.space.name).tag(UUID?.some(entry.space.id))
                }
                // Un dossier supprimé depuis reste choisi tant qu'on n'a pas changé : on le voit et on peut le retirer.
                if let id = filter.spaceId, tree.space(id: id) == nil {
                    Text("Dossier supprimé", bundle: .module).tag(UUID?.some(id))
                }
            } label: {
                Text("Dossier", bundle: .module)
            }
        } header: {
            Text("Rangement", bundle: .module)
        }

        Section {
            Toggle(isOn: $filter.hasReminder) { Text("Avec un rappel", bundle: .module) }
            Toggle(isOn: $filter.hasTimeBlock) { Text("Avec une heure", bundle: .module) }
            Toggle(isOn: $filter.recurringOnly) { Text("Qui se répètent", bundle: .module) }
        } header: {
            Text("Autres critères", bundle: .module)
        }
    }

    private func priorityToggle(_ priority: TaskItem.Priority, title: Text) -> some View {
        Toggle(
            isOn: Binding(
                get: { filter.priorities.contains(priority) },
                set: { isOn in
                    if isOn { filter.priorities.insert(priority) } else { filter.priorities.remove(priority) }
                })
        ) {
            Label {
                title
            } icon: {
                PriorityCircle(priority: priority)
            }
        }
        .accessibilityIdentifier("taskfilter.priority.\(priority.rawValue)")
    }
}

/// Création ou modification d'une liste intelligente de tâches : un nom et des critères (D128).
struct SmartTaskListSheet: View {
    let services: AppServices
    /// La liste qu'on modifie, ou `nil` pour une nouvelle.
    let existing: SmartTaskList?

    @State private var name: String
    @State private var filter: TaskFilter
    @State private var tree = SpaceTree()
    @Environment(\.dismiss) private var dismiss

    init(services: AppServices, existing: SmartTaskList? = nil) {
        self.services = services
        self.existing = existing
        _name = State(initialValue: existing?.name ?? "")
        _filter = State(initialValue: existing?.filter ?? TaskFilter())
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !filter.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $name) { Text("Nom", bundle: .module) }
                        .accessibilityIdentifier("smarttasklist.name")
                } footer: {
                    Text("Cette liste montre les tâches qui répondent aux critères choisis, sans rien déplacer.", bundle: .module)
                }
                TaskFilterForm(filter: $filter, tree: tree)
            }
            .navigationTitle(Text("Liste intelligente", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Annuler", bundle: .module) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        save()
                    } label: {
                        Text("Enregistrer", bundle: .module)
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("smarttasklist.save")
                }
            }
            .task {
                do {
                    for try await overview in services.spaces.observeOverview() { tree = overview.tree }
                } catch {}
            }
        }
    }

    private func save() {
        var list = existing ?? SmartTaskList(name: "")
        list.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        list.filter = filter
        Task {
            try? await services.smartTaskLists.save(list)
            dismiss()
        }
    }
}
