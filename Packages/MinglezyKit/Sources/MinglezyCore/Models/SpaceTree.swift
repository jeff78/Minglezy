import Foundation

/// Les espaces vivants rangés sur deux niveaux au plus (décision D4).
///
/// À la racine, des dossiers. Dans un dossier racine, d'autres dossiers. Un espace dont le parent
/// est à la corbeille remonte à la racine tant que ce parent n'est pas restauré.
public struct SpaceTree: Sendable, Equatable {
    public let roots: [Space]
    private let childrenByParent: [UUID: [Space]]
    private let spacesById: [UUID: Space]

    public init(spaces: [Space] = []) {
        let live = spaces.filter { $0.deletedAt == nil }
        var byId: [UUID: Space] = [:]
        for space in live { byId[space.id] = space }

        var roots: [Space] = []
        var children: [UUID: [Space]] = [:]
        // Un dossier n'est rangé que sous une vraie racine : un parent vivant qui n'a pas lui-même de parent vivant. Sinon il
        // remonte à la racine. Deux rangements croisés sur deux appareils (A dans B, B dans A) ou une restauration qui ferait un
        // troisième niveau ne cachent ainsi plus aucun dossier (D147).
        func isRoot(_ space: Space) -> Bool {
            guard let parentId = space.parentId, parentId != space.id else { return true }
            return byId[parentId] == nil
        }
        for space in live {
            if let parentId = space.parentId, parentId != space.id, let parent = byId[parentId], isRoot(parent) {
                children[parentId, default: []].append(space)
            } else {
                roots.append(space)
            }
        }
        self.spacesById = byId
        self.roots = roots.sorted(by: Self.isOrderedBefore)
        self.childrenByParent = children.mapValues { $0.sorted(by: Self.isOrderedBefore) }
    }

    public func space(id: UUID) -> Space? {
        spacesById[id]
    }

    public func children(of id: UUID) -> [Space] {
        childrenByParent[id] ?? []
    }

    /// Tous les espaces dans l'ordre d'affichage, avec leur niveau d'imbrication (0 ou 1).
    public var flattened: [(space: Space, depth: Int)] {
        roots.flatMap { root in
            [(root, 0)] + children(of: root.id).map { ($0, 1) }
        }
    }

    /// Vrai si l'espace peut être rangé dans ce dossier (ou à la racine quand `parent` est `nil`).
    /// Seul un dossier racine reçoit des espaces, et un espace qui en contient déjà ne peut pas descendre d'un niveau.
    public func canMove(_ space: Space, into parent: Space?) -> Bool {
        guard let parent else { return true }
        return parent.id != space.id
            && parent.parentId == nil
            && children(of: space.id).isEmpty
    }

    /// Les dossiers où cet espace peut être rangé.
    public func parentChoices(for space: Space) -> [Space] {
        roots.filter { canMove(space, into: $0) }
    }

    private static func isOrderedBefore(_ lhs: Space, _ rhs: Space) -> Bool {
        if lhs.sortOrder != rhs.sortOrder { return lhs.sortOrder < rhs.sortOrder }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}
