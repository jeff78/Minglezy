import Foundation

/// Rend les tâches en Markdown ou en CSV.
public enum TaskExport {
    /// - Parameter spaceName: le nom de l'espace d'une tâche, d'après son identifiant.
    public static func markdown(_ tasks: [TaskItem], spaceName: (UUID) -> String?) -> String {
        let open = tasks.filter { $0.status == .todo }
        let done = tasks.filter { $0.status == .done }
        var lines = ["# Tâches", ""]

        func section(_ title: String, _ items: [TaskItem]) {
            guard !items.isEmpty else { return }
            lines.append("## " + title)
            lines.append("")
            for task in items {
                var line = (task.status == .done ? "- [x] " : "- [ ] ") + task.title
                var notes: [String] = []
                if let due = task.dueAt { notes.append("échéance " + ExportDates.day(due)) }
                if let label = priorityLabel(task.priority) { notes.append("priorité " + label) }
                if let spaceId = task.spaceId, let name = spaceName(spaceId) { notes.append("espace " + name) }
                if task.isFavorite { notes.append("favori") }
                if !notes.isEmpty { line += " (" + notes.joined(separator: ", ") + ")" }
                lines.append(line)
                for detail in task.details.split(separator: "\n", omittingEmptySubsequences: true) {
                    lines.append("  " + detail)
                }
            }
            lines.append("")
        }
        section("À faire", open)
        section("Terminées", done)
        if open.isEmpty && done.isEmpty { lines.append("Aucune tâche.") }
        return lines.joined(separator: "\n") + "\n"
    }

    /// CSV selon la RFC 4180, en UTF-8 avec marque d'ordre des octets pour que les tableurs lisent bien les accents.
    public static func csv(_ tasks: [TaskItem], spaceName: (UUID) -> String?, noteTitle: (UUID) -> String?) -> String {
        let header = ["titre", "details", "echeance", "rappel", "priorite", "statut", "termine_le", "espace", "note_d_origine", "favori"]
        var rows = [header.joined(separator: ",")]
        for task in tasks {
            let fields: [String] = [
                task.title,
                task.details,
                task.dueAt.map { ExportDates.day($0) } ?? "",
                task.reminderAt.map { ExportDates.moment($0) } ?? "",
                priorityName(task.priority),
                task.status == .done ? "terminee" : "a_faire",
                task.completedAt.map { ExportDates.moment($0) } ?? "",
                task.spaceId.flatMap(spaceName) ?? "",
                task.sourceNoteId.flatMap(noteTitle) ?? "",
                task.isFavorite ? "oui" : "non",
            ]
            rows.append(fields.map(quote).joined(separator: ","))
        }
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }

    static func quote(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func priorityLabel(_ priority: TaskItem.Priority) -> String? {
        switch priority {
        case .unset: nil
        case .low: "basse"
        case .medium: "moyenne"
        case .high: "haute"
        }
    }

    private static func priorityName(_ priority: TaskItem.Priority) -> String {
        priorityLabel(priority) ?? "aucune"
    }
}
