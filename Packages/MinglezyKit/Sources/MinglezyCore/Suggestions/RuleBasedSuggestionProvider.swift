import Foundation

/// Suggestions locales fondées sur des règles simples, sans IA ni réseau (brief, section 4).
///
/// Une seule suggestion à la fois, dans cet ordre : une date dans le texte, des cases à cocher,
/// un mot du titre qui correspond à un dossier ou un projet, le dossier utilisé le plus récemment.
public struct RuleBasedSuggestionProvider: SuggestionProvider {
    public init() {}

    public func suggestion(for note: Note, context: SuggestionContext) async -> Suggestion? {
        let blocks = note.blockList
        if !context.hasTasksFromNote {
            if let dueDate = Self.firstUpcomingDate(in: note.plainText + " " + note.title, context: context),
                let title = note.suggestedTitle
            {
                return Suggestion(noteId: note.id, kind: .createTask(title: title, dueDate: dueDate))
            }
            let titles = Self.openCheckboxTitles(in: blocks)
            if !titles.isEmpty {
                return Suggestion(noteId: note.id, kind: .createTasks(titles: titles))
            }
        }
        if note.spaceId == nil,
            let space = Self.spaceMatchingTitle(of: note, in: context)
                ?? Self.recentSpace(in: context)
        {
            return Suggestion(noteId: note.id, kind: .moveToSpace(id: space.id, name: space.name))
        }
        return nil
    }

    // MARK: - Cases à cocher

    /// Le texte de chaque case à cocher non cochée.
    static func openCheckboxTitles(in blocks: [NoteBlock], limit: Int = 50) -> [String] {
        blocks
            .filter { $0.kind == .checkbox && !$0.isChecked }
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(limit)
            .map { $0 }
    }

    // MARK: - Dates

    /// La première date d'aujourd'hui ou à venir écrite dans le texte. Seules les dates avec au moins
    /// un chiffre comptent (« 12 mars », « 2030-05-14 ») : un mois ou un jour seul, comme « mai », n'est pas une échéance.
    static func firstUpcomingDate(in text: String, context: SuggestionContext) -> Date? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        let startOfToday = context.calendar.startOfDay(for: context.now)
        for match in detector.matches(in: text, options: [], range: range) {
            guard let date = match.date, date >= startOfToday, let swiftRange = Range(match.range, in: text) else { continue }
            if text[swiftRange].contains(where: \.isNumber) {
                return date
            }
        }
        return nil
    }

    // MARK: - Dossiers et projets

    /// L'espace dont un mot du nom se retrouve dans le titre de la note.
    static func spaceMatchingTitle(of note: Note, in context: SuggestionContext) -> Space? {
        guard let title = note.suggestedTitle else { return nil }
        let titleWords = words(in: title)
        guard !titleWords.isEmpty else { return nil }

        var best: (space: Space, score: Int)?
        for (space, _) in context.spaces.flattened where space.status == .active && space.id != note.spaceId {
            let score = words(in: space.name).intersection(titleWords).count
            guard score > 0 else { continue }
            if best == nil || score > best?.score ?? 0 { best = (space, score) }
        }
        return best?.space
    }

    static func recentSpace(in context: SuggestionContext) -> Space? {
        guard let id = context.recentSpaceId, let space = context.spaces.space(id: id), space.status == .active else { return nil }
        return space
    }

    /// Les mots d'au moins trois lettres, sans accents ni casse, et sans « s » final : « courses » et « course » se rejoignent.
    static func words(in text: String) -> Set<String> {
        let folded = text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr"))
        let parts = folded.components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 3 }
        return Set(parts.map { $0.hasSuffix("s") && $0.count > 3 ? String($0.dropLast()) : $0 })
    }
}
