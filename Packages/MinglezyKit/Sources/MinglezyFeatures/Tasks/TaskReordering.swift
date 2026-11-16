import CoreTransferable
import MinglezyCore
import SwiftUI

/// Ce qu'on porte avec le doigt quand on glisse une tâche : son identifiant, rien d'autre (D101).
struct TaskDragItem: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}

/// Le glisser-déposer des tâches ouvertes, partagé par l'onglet Tâches et les dossiers : un appui long sur la ligne la soulève,
/// la liste ouvre un espace sous le doigt, et la tâche garde sa place une fois lâchée (D101).
@MainActor
enum TaskReordering {
    /// Range la tâche à son nouvel endroit. `tasks` est la liste telle qu'elle s'affichait avant le geste. Un endroit au-delà de
    /// la dernière tâche (sur les lignes qui suivent, voir `Entry`) range la tâche en dernier.
    static func move(_ tasks: [TaskItem], from source: IndexSet, to destination: Int, services: AppServices) {
        guard let first = source.first, tasks.indices.contains(first) else { return }
        var ordered = tasks
        ordered.move(fromOffsets: source, toOffset: min(destination, tasks.count))
        let moved = tasks[first].id
        Task { try? await services.tasks.reorder(orderedIds: ordered.map(\.id), moved: moved) }
    }

    /// Une tâche lâchée dans la liste, à la position `destination`. Ce qui ne vient pas de cette liste est ignoré.
    @discardableResult
    static func drop(_ items: [TaskDragItem], into tasks: [TaskItem], at destination: Int, services: AppServices) -> Bool {
        guard let item = items.first, let index = tasks.firstIndex(where: { $0.id == item.id }) else { return false }
        move(tasks, from: IndexSet(integer: index), to: destination, services: services)
        return true
    }

    /// Une ligne du `ForEach` qui porte le glisser-déposer : les tâches, puis les lignes qui les suivent (les prochaines fois, la
    /// ligne d'ajout). Une tâche ne se dépose que sur les lignes de ce `ForEach` : lâchée sur la ligne d'ajout, sous la dernière
    /// tâche, elle revenait à sa place. Les lignes qui suivent en font donc partie, et y déposer range la tâche en dernier.
    /// Elles ne portent pas `moveDisabled` : une ligne qui ne peut pas bouger ne reçoit pas non plus de dépôt.
    struct Entry: Identifiable {
        enum Kind {
            case task(TaskItem)
            case trailing(TaskItem)
            case addRow
        }

        let id: String
        let kind: Kind
    }

    /// Les tâches, les lignes qui les suivent (`trailing`, grisées), puis la ligne d'ajout si `includesAddRow`.
    static func entries(of tasks: [TaskItem], trailing: [TaskItem] = [], includesAddRow: Bool = true) -> [Entry] {
        tasks.map { Entry(id: "task.\($0.id.uuidString)", kind: .task($0)) }
            + trailing.map { Entry(id: "trailing.\($0.id.uuidString)", kind: .trailing($0)) }
            + (includesAddRow ? [Entry(id: "addRow", kind: .addRow)] : [])
    }
}

extension View {
    /// Rend une ligne de tâche ouverte glissable par un appui long.
    func draggableTask(_ task: TaskItem) -> some View {
        draggable(TaskDragItem(id: task.id))
    }
}

/// Une case du mois qui reçoit une tâche déposée : la tâche prend ce jour pour échéance (D102).
///
/// Le jour survolé est mémorisé **ici**, dans la case, et pas dans la vue du calendrier. Sinon chaque survol redessine toute la
/// page, y compris la ligne qu'on porte, et le système annule le glisser (constaté dans le simulateur).
struct DayDropTarget: ViewModifier {
    let day: Date
    let services: AppServices
    @State private var isTargeted = false
    @State private var drops = 0

    func body(content: Content) -> some View {
        content
            .overlay {
                if isTargeted {
                    Rectangle().fill(Color.accentColor.opacity(0.25)).allowsHitTesting(false)
                }
            }
            .dropDestination(for: TaskDragItem.self) { items, _ in
                guard let item = items.first else { return false }
                drops += 1
                Task { try? await services.tasks.reschedule(id: item.id, to: day) }
                return true
            } isTargeted: { isTargeted = $0 }
            .sensoryFeedback(.success, trigger: drops)
    }
}
