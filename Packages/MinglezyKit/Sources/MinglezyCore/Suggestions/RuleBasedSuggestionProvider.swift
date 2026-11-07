import Foundation

/// Suggestions locales fondées sur des règles simples, sans IA ni réseau (brief, section 4).
///
/// Une seule suggestion à la fois, dans cet ordre : une date dans le texte, puis des cases à cocher.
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
}
