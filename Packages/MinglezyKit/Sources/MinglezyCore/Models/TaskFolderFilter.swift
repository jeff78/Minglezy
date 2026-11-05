import Foundation

/// Ce que l'onglet Tâches montre : toutes les tâches, celles d'un espace (sous-espaces compris),
/// ou celles qui ne sont rangées nulle part.
public enum TaskFolderFilter: Hashable, Sendable {
    case all
    case unfiled
    case space(UUID)

    /// L'espace choisi, s'il y en a un.
    public var spaceId: UUID? {
        if case .space(let id) = self { id } else { nil }
    }

    /// Vrai si la tâche reste visible avec ce filtre.
    /// Une tâche dont l'espace n'existe plus, par exemple à la corbeille, compte comme « sans espace » (D7).
    public func includes(_ task: TaskItem, in tree: SpaceTree) -> Bool {
        switch self {
        case .all:
            return true
        case .unfiled:
            return task.spaceId.flatMap(tree.space(id:)) == nil
        case .space(let id):
            guard let spaceId = task.spaceId else { return false }
            return spaceId == id || tree.children(of: id).contains { $0.id == spaceId }
        }
    }

    /// Le filtre à appliquer vraiment : un espace qui n'existe plus ne cache plus rien.
    public func resolved(in tree: SpaceTree) -> TaskFolderFilter {
        if case .space(let id) = self, tree.space(id: id) == nil { return .all }
        return self
    }
}

/// Les puces proposées au-dessus de la liste des tâches.
///
/// Une puce par dossier de premier niveau qui a des tâches ouvertes, sous-dossiers compris : un sous-dossier n'a
/// pas de puce à part. Une puce « Sans espace » s'ajoute quand des tâches ouvertes ne sont rangées nulle part.
/// Le choix en cours reste toujours proposé, même si sa dernière tâche vient d'être terminée, pour pouvoir
/// revenir en arrière. La rangée ne s'affiche que s'il y a quelque chose à choisir.
public struct TaskFolderChips: Equatable, Sendable {
    public let folders: [Space]
    public let hasUnfiled: Bool
    public let isVisible: Bool

    public init(openTasks: [TaskItem], in tree: SpaceTree, keeping selected: TaskFolderFilter = .all) {
        let rootIds = Set(tree.roots.map(\.id))
        var activeRoots = Set<UUID>()
        var hasUnfiled = false
        for task in openTasks {
            guard let spaceId = task.spaceId, let space = tree.space(id: spaceId) else {
                hasUnfiled = true
                continue
            }
            if rootIds.contains(space.id) {
                activeRoots.insert(space.id)
            } else if let parentId = space.parentId {
                activeRoots.insert(parentId)
            }
        }
        if let kept = selected.spaceId { activeRoots.insert(kept) }

        self.folders = tree.roots.filter { activeRoots.contains($0.id) }
        self.hasUnfiled = hasUnfiled || selected == .unfiled
        self.isVisible = !folders.isEmpty || selected != .all
    }
}
