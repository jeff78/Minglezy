import Foundation

/// Un élément de la liste d'une tâche (décision D65), par exemple « Lait » dans la tâche « Courses ».
///
/// Ce n'est pas une tâche : pas d'échéance ni de rappel, et il n'apparaît pas dans les listes de tâches. Il vit dans
/// la tâche qui le porte et se synchronise avec elle.
public struct ChecklistItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var title: String
    public var isDone: Bool

    public init(id: UUID = UUID(), title: String, isDone: Bool = false) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }
}

extension [ChecklistItem] {
    /// Le texte enregistré dans la synchronisation, `nil` pour une liste vide.
    public var syncText: String? {
        guard !isEmpty else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Lit le texte de la synchronisation. Un texte illisible, par exemple venu d'une version plus récente, donne une liste vide.
    public init(syncText: String?) {
        guard let data = syncText?.data(using: .utf8), let items = try? JSONDecoder().decode([ChecklistItem].self, from: data) else {
            self = []
            return
        }
        self = items
    }

    /// Éléments faits et total, pour afficher « 2/5 ».
    public var progress: (done: Int, total: Int) {
        (filter(\.isDone).count, count)
    }
}
