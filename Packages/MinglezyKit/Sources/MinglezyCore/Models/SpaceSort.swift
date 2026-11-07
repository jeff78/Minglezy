import Foundation

/// L'ordre de la liste des dossiers : sur quoi on trie et dans quel sens (D109). Le même que pour les notes (`NoteSort`).
public struct SpaceSort: Codable, Sendable, Equatable, Hashable {
    public enum Key: String, Codable, Sendable, CaseIterable {
        case modified, created, name
    }

    public var key: Key
    public var ascending: Bool

    /// Le sens naturel de chaque critère : les dates du plus récent au plus ancien, les noms de A à Z.
    public init(key: Key = .name, ascending: Bool? = nil) {
        self.key = key
        self.ascending = ascending ?? (key == .name)
    }

    public func isOrderedBefore(_ lhs: Space, _ rhs: Space) -> Bool {
        let order: ComparisonResult
        switch key {
        case .modified: order = Self.compare(lhs.updatedAt, rhs.updatedAt)
        case .created: order = Self.compare(lhs.createdAt, rhs.createdAt)
        case .name: order = lhs.name.localizedStandardCompare(rhs.name)
        }
        if order == .orderedSame {
            // Deux dossiers à égalité gardent toujours le même ordre : par nom, puis par identifiant.
            let byName = lhs.name.localizedStandardCompare(rhs.name)
            if byName != .orderedSame { return byName == .orderedAscending }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return (order == .orderedAscending) == ascending
    }

    public func sorted(_ spaces: [Space]) -> [Space] {
        spaces.sorted(by: isOrderedBefore)
    }

    private static func compare(_ lhs: Date, _ rhs: Date) -> ComparisonResult {
        lhs == rhs ? .orderedSame : (lhs < rhs ? .orderedAscending : .orderedDescending)
    }
}
