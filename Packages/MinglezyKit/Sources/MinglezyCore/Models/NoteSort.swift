import Foundation

/// L'ordre d'une liste de notes : sur quoi on trie et dans quel sens (décision D80).
public struct NoteSort: Codable, Sendable, Equatable, Hashable {
    public enum Key: String, Codable, Sendable, CaseIterable {
        case modified, created, title
    }

    public var key: Key
    public var ascending: Bool

    /// Le sens naturel de chaque critère : les dates du plus récent au plus ancien, les titres de A à Z.
    public init(key: Key = .modified, ascending: Bool? = nil) {
        self.key = key
        self.ascending = ascending ?? (key == .title)
    }

    public func isOrderedBefore(_ lhs: NoteListItem, _ rhs: NoteListItem) -> Bool {
        let order: ComparisonResult
        switch key {
        case .modified: order = Self.compare(lhs.updatedAt, rhs.updatedAt)
        case .created: order = Self.compare(lhs.createdAt, rhs.createdAt)
        case .title:
            order = (lhs.displayTitle ?? "").localizedStandardCompare(rhs.displayTitle ?? "")
        }
        if order == .orderedSame {
            // Deux notes à égalité gardent toujours le même ordre : la plus récemment modifiée d'abord.
            return lhs.updatedAt != rhs.updatedAt ? lhs.updatedAt > rhs.updatedAt : lhs.id.uuidString < rhs.id.uuidString
        }
        return (order == .orderedAscending) == ascending
    }

    public func sorted(_ items: [NoteListItem]) -> [NoteListItem] {
        guard key == .title else { return items.sorted(by: isOrderedBefore) }
        // Le titre affiché se calcule une fois par note, pas à chaque comparaison : avec 10 000 notes, le tri passait de
        // plus d'une seconde à quelques dizaines de millisecondes (D147). Même ordre qu'`isOrderedBefore`.
        let keyed = items.map { (item: $0, title: $0.displayTitle ?? "") }
        return keyed.sorted { lhs, rhs in
            let order = lhs.title.localizedStandardCompare(rhs.title)
            if order == .orderedSame {
                let (first, second) = (lhs.item, rhs.item)
                return first.updatedAt != second.updatedAt
                    ? first.updatedAt > second.updatedAt : first.id.uuidString < second.id.uuidString
            }
            return (order == .orderedAscending) == ascending
        }.map(\.item)
    }

    private static func compare(_ lhs: Date, _ rhs: Date) -> ComparisonResult {
        lhs == rhs ? .orderedSame : (lhs < rhs ? .orderedAscending : .orderedDescending)
    }
}

/// Un groupe de notes sous un même en-tête.
public struct NoteSection: Identifiable, Equatable, Sendable {
    public enum Kind: Hashable, Sendable {
        case pinned
        case today
        case lastWeek
        case lastMonth
        case month(year: Int, month: Int)
        case year(Int)
        /// Toutes les notes, quand on trie par titre.
        case all
    }

    public let kind: Kind
    public var items: [NoteListItem]
    public var id: Kind { kind }
}

extension NoteSort {
    /// Les notes épinglées d'abord, puis, quand on trie par date, des groupes à la manière d'Apple Notes : aujourd'hui,
    /// les 7 derniers jours, les 30 derniers jours, puis chaque mois de l'année et chaque année. Par titre, un seul groupe.
    public func sections(
        _ items: [NoteListItem],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [NoteSection] {
        let ordered = sorted(items)
        var sections: [NoteSection] = []
        let pinned = ordered.filter(\.isFavorite)
        if !pinned.isEmpty { sections.append(NoteSection(kind: .pinned, items: pinned)) }

        let others = ordered.filter { !$0.isFavorite }
        for item in others {
            let kind = key == .title ? NoteSection.Kind.all : bucket(for: item, now: now, calendar: calendar)
            if let last = sections.last, last.kind == kind {
                sections[sections.count - 1].items.append(item)
            } else {
                sections.append(NoteSection(kind: kind, items: [item]))
            }
        }
        return sections
    }

    private func bucket(for item: NoteListItem, now: Date, calendar: Calendar) -> NoteSection.Kind {
        let date = key == .created ? item.createdAt : item.updatedAt
        if date >= calendar.startOfDay(for: now) { return .today }
        if date >= (calendar.date(byAdding: .day, value: -7, to: now) ?? now) { return .lastWeek }
        if date >= (calendar.date(byAdding: .day, value: -30, to: now) ?? now) { return .lastMonth }
        let parts = calendar.dateComponents([.year, .month], from: date)
        let year = parts.year ?? 0
        if year == calendar.component(.year, from: now) { return .month(year: year, month: parts.month ?? 1) }
        return .year(year)
    }
}
