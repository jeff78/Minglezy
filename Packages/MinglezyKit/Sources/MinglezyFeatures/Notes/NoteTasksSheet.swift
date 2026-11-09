import MinglezyCore
import SwiftUI

/// Les tâches qui viennent d'une note, ouvertes d'abord. On y coche une tâche ou on l'ouvre, sans quitter la note.
struct NoteTasksSheet: View {
    let model: NoteEditorModel
    let services: AppServices
    @State private var editing: TaskItem?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let open = TaskGrouping.sections(for: model.noteTasks.filter { $0.status == .todo }).flatMap(\.tasks)
        let done = model.noteTasks.filter { $0.status == .done }
        NavigationStack {
            Group {
                if open.isEmpty && done.isEmpty {
                    ContentUnavailableView {
                        Label {
                            Text("Aucune tâche", bundle: .module)
                        } icon: {
                            Image(systemName: "checklist")
                        }
                    }
                } else {
                    List {
                        if !open.isEmpty {
                            Section {
                                ForEach(open) { task in row(task) }
                            }
                        }
                        if !done.isEmpty {
                            Section {
                                ForEach(done) { task in row(task) }
                            } header: {
                                Text("Terminées", bundle: .module)
                            }
                        }
                    }
                }
            }
            .navigationTitle(Text("Tâches de la note", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // La croix du système, comme dans les apps d'Apple (D133).
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier("note.tasks.done")
                }
            }
        }
        .sheet(item: $editing) { task in
            TaskEditorScreen(task: task, services: services, isNew: false)
        }
    }

    private func row(_ task: TaskItem) -> some View {
        TaskRow(
            task: task,
            onToggle: { Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) } },
            onOpen: { editing = task }
        )
    }
}
