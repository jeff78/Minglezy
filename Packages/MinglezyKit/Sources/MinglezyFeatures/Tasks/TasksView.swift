import MinglezyCore
import Observation
import SwiftUI

/// Suit les tâches dans la base : les listes se mettent à jour à chaque modification.
@MainActor
@Observable
final class TaskListModel {
    private(set) var lists = TaskLists()
    private(set) var hasLoaded = false

    func observe(_ repository: TaskRepository) async {
        do {
            for try await lists in repository.observeLists() {
                self.lists = lists
                hasLoaded = true
            }
        } catch {
            hasLoaded = true
        }
    }
}

/// Les tâches, en liste regroupée par échéance ou en calendrier.
public struct TasksView: View {
    private let services: AppServices
    @State private var model = TaskListModel()
    @State private var editing: Editing?
    @State private var moving: MoveTarget?
    @State private var showsCalendar = false

    /// La tâche ouverte dans la feuille, existante ou toute neuve.
    private struct Editing: Identifiable {
        let task: TaskItem
        let isNew: Bool
        var id: UUID { task.id }
    }

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        let sections = TaskGrouping.sections(for: model.lists.open)
        Group {
            if showsCalendar {
                TaskCalendarView(services: services)
            } else if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else if sections.isEmpty && model.lists.done.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Aucune tâche", bundle: .module)
                    } icon: {
                        Image(systemName: "checklist")
                    }
                } description: {
                    Text("Les tâches que tu crées apparaîtront ici avec leur échéance.", bundle: .module)
                } actions: {
                    Button {
                        editing = Editing(task: TaskItem(), isNew: true)
                    } label: {
                        Text("Ajouter une tâche", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("tasks.add")
                }
            } else {
                List {
                    ForEach(sections) { section in
                        Section {
                            ForEach(section.tasks) { task in
                                row(for: task)
                            }
                        } header: {
                            header(for: section.kind)
                        }
                    }
                    if !model.lists.done.isEmpty {
                        Section {
                            ForEach(model.lists.done) { task in
                                row(for: task)
                            }
                        } header: {
                            Text("Terminées", bundle: .module)
                        }
                    }
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .navigationTitle(Text("Tâches", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsCalendar.toggle()
                } label: {
                    Image(systemName: showsCalendar ? "list.bullet" : "calendar")
                }
                .accessibilityLabel(
                    showsCalendar ? Text("Afficher la liste", bundle: .module) : Text("Afficher le calendrier", bundle: .module)
                )
                .accessibilityIdentifier("tasks.viewMode")
            }
        }
        .task { await model.observe(services.tasks) }
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { target in
            TaskEditorScreen(task: target.task, services: services, isNew: target.isNew)
        }
    }

    private func row(for task: TaskItem) -> some View {
        TaskRow(
            task: task,
            onToggle: { toggle(task) },
            onOpen: { editing = Editing(task: task, isNew: false) }
        )
        .taskActions(task, services: services, moving: $moving)
    }

    @ViewBuilder
    private func header(for kind: TaskSection.Kind) -> some View {
        switch kind {
        case .overdue: Text("En retard", bundle: .module).foregroundStyle(.red)
        case .today: Text("Aujourd'hui", bundle: .module)
        case .upcoming: Text("À venir", bundle: .module)
        case .noDate: Text("Sans date", bundle: .module)
        }
    }

    private func toggle(_ task: TaskItem) {
        Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { TasksView(services: services) }
    }
}
