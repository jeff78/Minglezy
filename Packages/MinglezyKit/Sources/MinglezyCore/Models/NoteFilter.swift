import Foundation

/// Les critères qui font le tri dans les notes (décision D81). Un filtre vide garde tout.
/// Les critères se cumulent : une note doit tous les remplir. Ce sont aussi les règles d'un dossier intelligent.
public struct NoteFilter: Codable, Sendable, Equatable, Hashable {
    /// Quand il y a plusieurs étiquettes : la note les porte toutes, ou au moins une.
    public enum TagMatch: String, Codable, Sendable, CaseIterable {
        case all, any
    }

    /// Une période qui remonte depuis maintenant.
    public enum Window: String, Codable, Sendable, CaseIterable {
        case today, week, month, year

        /// Le début de la période.
        func start(now: Date, calendar: Calendar) -> Date {
            switch self {
            case .today: calendar.startOfDay(for: now)
            case .week: calendar.date(byAdding: .day, value: -7, to: now) ?? now
            case .month: calendar.date(byAdding: .day, value: -30, to: now) ?? now
            case .year: calendar.date(byAdding: .year, value: -1, to: now) ?? now
            }
        }
    }

    /// Les étiquettes demandées, en minuscules et sans le dièse.
    public var tags: [String] = []
    public var tagMatch: TagMatch = .all
    /// Le dossier demandé, avec ses sous-dossiers.
    public var spaceId: UUID?
    public var pinnedOnly = false
    public var hasChecklist = false
    public var hasImages = false
    public var hasTables = false
    public var hasAttachments = false
    public var modified: Window?
    public var created: Window?

    public init() {}

    public var isEmpty: Bool {
        self == NoteFilter()
    }

    /// Le nombre de critères posés, pour l'afficher sur le bouton de filtre.
    public var activeCount: Int {
        [
            !tags.isEmpty, spaceId != nil, pinnedOnly, hasChecklist, hasImages, hasTables, hasAttachments, modified != nil,
            created != nil,
        ].filter { $0 }.count
    }

    public func matches(_ item: NoteListItem, tree: SpaceTree, now: Date = .now, calendar: Calendar = .current) -> Bool {
        if pinnedOnly, !item.isFavorite { return false }
        if hasChecklist, !item.hasChecklist { return false }
        if hasImages, !item.hasImages { return false }
        if hasTables, !item.hasTables { return false }
        if hasAttachments, !item.hasAttachments { return false }
        if !tags.isEmpty {
            let own = Set(item.tags)
            switch tagMatch {
            case .all: if !tags.allSatisfy(own.contains) { return false }
            case .any: if !tags.contains(where: own.contains) { return false }
            }
        }
        if let spaceId {
            // Un dossier supprimé ne contient plus rien : mieux vaut une liste vide qu'un filtre qui n'en est plus un.
            guard tree.space(id: spaceId) != nil, let noteSpace = item.spaceId else { return false }
            if noteSpace != spaceId, !tree.children(of: spaceId).contains(where: { $0.id == noteSpace }) { return false }
        }
        if let modified, item.updatedAt < modified.start(now: now, calendar: calendar) { return false }
        if let created, item.createdAt < created.start(now: now, calendar: calendar) { return false }
        return true
    }

    public func apply(to items: [NoteListItem], tree: SpaceTree, now: Date = .now, calendar: Calendar = .current) -> [NoteListItem] {
        isEmpty ? items : items.filter { matches($0, tree: tree, now: now, calendar: calendar) }
    }

    // MARK: - Enregistrement

    private enum CodingKeys: String, CodingKey {
        case tags, tagMatch, spaceId, pinnedOnly, hasChecklist, hasImages, hasTables, hasAttachments, modified, created
    }

    /// Un champ absent ou inconnu (venu d'une version plus récente) vaut « pas de critère ».
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        tags = (try? container.decodeIfPresent([String].self, forKey: .tags)) ?? []
        tagMatch = (try? container.decodeIfPresent(TagMatch.self, forKey: .tagMatch)) ?? .all
        spaceId = try? container.decodeIfPresent(UUID.self, forKey: .spaceId)
        pinnedOnly = (try? container.decodeIfPresent(Bool.self, forKey: .pinnedOnly)) ?? false
        hasChecklist = (try? container.decodeIfPresent(Bool.self, forKey: .hasChecklist)) ?? false
        hasImages = (try? container.decodeIfPresent(Bool.self, forKey: .hasImages)) ?? false
        hasTables = (try? container.decodeIfPresent(Bool.self, forKey: .hasTables)) ?? false
        hasAttachments = (try? container.decodeIfPresent(Bool.self, forKey: .hasAttachments)) ?? false
        modified = (try? container.decodeIfPresent(Window.self, forKey: .modified)) ?? nil
        created = (try? container.decodeIfPresent(Window.self, forKey: .created)) ?? nil
    }

    /// Seuls les critères posés sont écrits.
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if !tags.isEmpty {
            try container.encode(tags, forKey: .tags)
            try container.encode(tagMatch, forKey: .tagMatch)
        }
        try container.encodeIfPresent(spaceId, forKey: .spaceId)
        if pinnedOnly { try container.encode(true, forKey: .pinnedOnly) }
        if hasChecklist { try container.encode(true, forKey: .hasChecklist) }
        if hasImages { try container.encode(true, forKey: .hasImages) }
        if hasTables { try container.encode(true, forKey: .hasTables) }
        if hasAttachments { try container.encode(true, forKey: .hasAttachments) }
        try container.encodeIfPresent(modified, forKey: .modified)
        try container.encodeIfPresent(created, forKey: .created)
    }

    var json: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
    }

    init(json: String) {
        self = (try? JSONDecoder().decode(NoteFilter.self, from: Data(json.utf8))) ?? NoteFilter()
    }
}
