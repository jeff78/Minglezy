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
/// Une puce par dossier de premier niveau qui a des tâches ouvertes, sous-dossiers compris. Une puce « Sans dossier »
/// s'ajoute quand des tâches ouvertes ne sont rangées nulle part. Le choix en cours reste toujours proposé, même si
/// sa dernière tâche vient d'être terminée, pour pouvoir revenir en arrière. La rangée ne s'affiche que s'il y a
/// quelque chose à choisir.
///
/// Au-delà de `maxVisible` dossiers, la rangée ne garde que ceux qui ont le plus de tâches ouvertes (et le choix en
/// cours), et `overflow` dit combien d'autres se trouvent dans la feuille de choix (`entries`), où l'on cherche par nom
/// et où l'on peut aussi choisir un sous-dossier (D67).
public struct TaskFolderChips: Equatable, Sendable {
    /// Le nombre de dossiers au-delà duquel la rangée se limite aux plus utilisés.
    public static let maxVisible = 6

    /// Une ligne de la feuille de choix : un dossier, son niveau (0 ou 1) et ses tâches ouvertes.
    public struct Entry: Equatable, Sendable, Identifiable {
        public let space: Space
        public let depth: Int
        public let openCount: Int
        public var id: UUID { space.id }
    }

    /// Les puces affichées dans la rangée.
    public let folders: [Space]
    /// Le nombre de dossiers qui ont des tâches ouvertes mais pas de puce dans la rangée.
    public let overflow: Int
    public let hasUnfiled: Bool
    public let isVisible: Bool
    /// Tous les dossiers à choisir, dans l'ordre de l'arbre, avec leurs tâches ouvertes.
    public let entries: [Entry]
    public let openCount: Int
    public let unfiledCount: Int

    public init(openTasks: [TaskItem], in tree: SpaceTree, keeping selected: TaskFolderFilter = .all) {
        var ownCounts: [UUID: Int] = [:]
        var unfiledCount = 0
        for task in openTasks {
            if let spaceId = task.spaceId, tree.space(id: spaceId) != nil {
                ownCounts[spaceId, default: 0] += 1
            } else {
                unfiledCount += 1
            }
        }

        // Le choix en cours reste proposé, et son dossier de premier niveau avec lui.
        let selectedSpace = selected.spaceId.flatMap(tree.space(id:))
        let selectedRootId = selectedSpace.map { $0.parentId.flatMap { tree.space(id: $0) } != nil ? $0.parentId : $0.id } ?? nil

        var entries: [Entry] = []
        var rootCounts: [(root: Space, count: Int)] = []
        for root in tree.roots {
            let children = tree.children(of: root.id)
            let total = (ownCounts[root.id] ?? 0) + children.reduce(0) { $0 + (ownCounts[$1.id] ?? 0) }
            guard total > 0 || root.id == selectedRootId else { continue }
            rootCounts.append((root, total))
            entries.append(Entry(space: root, depth: 0, openCount: total))
            for child in children where (ownCounts[child.id] ?? 0) > 0 || child.id == selectedSpace?.id {
                entries.append(Entry(space: child, depth: 1, openCount: ownCounts[child.id] ?? 0))
            }
        }

        var shown = rootCounts
        if shown.count > Self.maxVisible {
            // Les plus utilisés d'abord (à égalité, l'ordre de l'arbre), mais jamais sans le choix en cours.
            let ranked = rootCounts.enumerated().sorted {
                $0.element.count != $1.element.count ? $0.element.count > $1.element.count : $0.offset < $1.offset
            }
            var kept = Set(ranked.prefix(Self.maxVisible).map(\.element.root.id))
            if let selectedRootId, !kept.contains(selectedRootId), let weakest = ranked.prefix(Self.maxVisible).last {
                kept.remove(weakest.element.root.id)
                kept.insert(selectedRootId)
            }
            shown = rootCounts.filter { kept.contains($0.root.id) }
        }

        var folders: [Space] = []
        for item in shown {
            folders.append(item.root)
            // Un sous-dossier choisi a sa propre puce, juste après son dossier.
            if let selectedSpace, selectedSpace.parentId == item.root.id { folders.append(selectedSpace) }
        }

        self.folders = folders
        self.overflow = rootCounts.count - shown.count
        self.hasUnfiled = unfiledCount > 0 || selected == .unfiled
        self.isVisible = !rootCounts.isEmpty || selected != .all
        self.entries = entries
        self.openCount = openTasks.count
        self.unfiledCount = unfiledCount
    }
}
