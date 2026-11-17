import Foundation

/// Rend les tâches en Markdown ou en CSV.
public enum TaskExport {
    /// - Parameter spaceName: le nom de l'espace d'une tâche, d'après son identifiant.
    public static func markdown(_ tasks: [TaskItem], spaceName: (UUID) -> String?) -> String {
        let open = tasks.filter { $0.status == .todo }
        let done = tasks.filter { $0.status == .done }
        var lines = ["# " + String(localized: "Tâches", bundle: .minglezyCore), ""]

        func section(_ title: String, _ items: [TaskItem]) {
            guard !items.isEmpty else { return }
            lines.append("## " + title)
            lines.append("")
            for task in items {
                var line = (task.status == .done ? "- [x] " : "- [ ] ") + task.title
                let remarks = notes(for: task, spaceName: spaceName)
                if !remarks.isEmpty { line += " (" + remarks.joined(separator: ", ") + ")" }
                lines.append(line)
                for detail in task.details.split(separator: "\n", omittingEmptySubsequences: true) {
                    lines.append("  " + detail)
                }
                for item in task.checklist {
                    lines.append("  - [" + (item.isDone ? "x" : " ") + "] " + item.title)
                }
            }
            lines.append("")
        }
        section(String(localized: "À faire", bundle: .minglezyCore), open)
        section(String(localized: "Terminées", bundle: .minglezyCore), done)
        if open.isEmpty && done.isEmpty { lines.append(String(localized: "Aucune tâche.", bundle: .minglezyCore)) }
        return lines.joined(separator: "\n") + "\n"
    }

    /// CSV selon la RFC 4180, en UTF-8 avec marque d'ordre des octets pour que les tableurs lisent bien les accents.
    /// Ses colonnes et ses valeurs sont un format de données : elles ne changent pas avec la langue (décision D140). Seul le séparateur
    /// suit la région, comme dans Numbers (voir `separator(for:)`, D180).
    public static func csv(
        _ tasks: [TaskItem],
        locale: Locale = .current,
        spaceName: (UUID) -> String?,
        noteTitle: (UUID) -> String?
    ) -> String {
        let delimiter = String(Self.separator(for: locale))
        let header = [
            "titre", "details", "echeance", "rappel", "priorite", "statut", "termine_le",
            "dossier", "note_d_origine", "favori", "repetition", "liste", "rappels_en_plus", "heure", "duree_minutes",
        ]
        var rows = [header.joined(separator: delimiter)]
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
                task.recurrence.map(recurrenceName) ?? "",
                task.checklist.map { ($0.isDone ? "[x] " : "[ ] ") + $0.title }.joined(separator: "\n"),
                task.extraReminders.map { ExportDates.moment($0) }.joined(separator: " / "),
                task.dueAt != nil ? (task.startMinute.map(clock) ?? "") : "",
                task.dueAt != nil ? (task.durationMinutes.map(String.init) ?? "") : "",
            ]
            rows.append(fields.map { quote(neutralized($0)) }.joined(separator: delimiter))
        }
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }

    /// Le séparateur des colonnes, comme Numbers : « ; » quand la région écrit les décimales avec une virgule (France, Allemagne,
    /// Brésil…), et « , » ailleurs. Excel range chaque valeur dans sa colonne selon ce même réglage : avec des virgules, Excel en
    /// français mettait toute la ligne dans la première colonne (D180).
    public static func separator(for locale: Locale) -> Character {
        locale.decimalSeparator == "," ? ";" : ","
    }

    /// Les précisions écrites entre parenthèses après le titre d'une tâche.
    private static func notes(for task: TaskItem, spaceName: (UUID) -> String?) -> [String] {
        var notes: [String] = []
        if let due = task.dueAt {
            let day = ExportDates.day(due)
            notes.append(String(localized: "échéance \(day)", bundle: .minglezyCore))
        }
        if let start = task.startMinute, task.dueAt != nil {
            let time = clock(start)
            if let duration = task.durationMinutes {
                notes.append(String(localized: "à \(time) pendant \(duration) min", bundle: .minglezyCore))
            } else {
                notes.append(String(localized: "à \(time)", bundle: .minglezyCore))
            }
        }
        if !task.extraReminders.isEmpty {
            let moments = task.extraReminders.map { ExportDates.moment($0) }.formatted(.list(type: .and))
            notes.append(String(localized: "rappels en plus \(moments)", bundle: .minglezyCore))
        }
        if let recurrence = task.recurrence {
            if let rule = task.recurrenceRule?.normalized(for: recurrence) {
                // Une répétition personnalisée se dit en entier (D145).
                let summary = RecurrenceText.summary(recurrence, rule: rule)
                notes.append(String(localized: "se répète \(summary)", bundle: .minglezyCore))
            } else {
                notes.append(recurrenceLabel(recurrence))
            }
        }
        if let label = priorityLabel(task.priority) { notes.append(label) }
        if let spaceId = task.spaceId, let name = spaceName(spaceId) {
            notes.append(String(localized: "dossier \(name)", bundle: .minglezyCore))
        }
        if task.isFavorite { notes.append(String(localized: "favori", bundle: .minglezyCore)) }
        return notes
    }

    /// « 14:30 », pour une heure comptée en minutes depuis minuit.
    private static func clock(_ minutes: Int) -> String {
        String(format: "%02d:%02d", minutes / 60, minutes % 60)
    }

    private static func recurrenceLabel(_ recurrence: Recurrence) -> String {
        switch recurrence {
        case .daily: String(localized: "se répète chaque jour", bundle: .minglezyCore)
        case .weekly: String(localized: "se répète chaque semaine", bundle: .minglezyCore)
        case .monthly: String(localized: "se répète chaque mois", bundle: .minglezyCore)
        case .yearly: String(localized: "se répète chaque année", bundle: .minglezyCore)
        }
    }

    private static func recurrenceName(_ recurrence: Recurrence) -> String {
        switch recurrence {
        case .daily: "quotidienne"
        case .weekly: "hebdomadaire"
        case .monthly: "mensuelle"
        case .yearly: "annuelle"
        }
    }

    /// Un tableur lit comme une formule un champ qui commence par « = », « + », « - » ou « @ », et peut l'exécuter
    /// à l'ouverture (injection de formule). C'est le cas d'un texte collé depuis ailleurs ou d'un titre proposé par l'IA,
    /// mais aussi d'un simple « +33 6… » ou « - acheter du pain », qu'Excel transforme en erreur. Une apostrophe en tête
    /// les garde en texte. Excel la masque, d'autres tableurs comme Numbers peuvent l'afficher.
    static func neutralized(_ field: String) -> String {
        guard let first = field.unicodeScalars.first, "=+-@\t\r".unicodeScalars.contains(first) else { return field }
        return "'" + field
    }

    /// Met entre guillemets un champ qui contient un séparateur, « , » ou « ; » quel que soit celui du fichier, un guillemet ou un saut
    /// de ligne. Un « ; » laissé nu ouvrait une nouvelle cellule dans Excel en français, et une formule y passait (D180).
    static func quote(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == ";" || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func priorityLabel(_ priority: TaskItem.Priority) -> String? {
        switch priority {
        case .unset: nil
        case .low: String(localized: "priorité basse", bundle: .minglezyCore)
        case .medium: String(localized: "priorité moyenne", bundle: .minglezyCore)
        case .high: String(localized: "priorité haute", bundle: .minglezyCore)
        }
    }

    /// La valeur de la colonne `priorite` du CSV.
    private static func priorityName(_ priority: TaskItem.Priority) -> String {
        switch priority {
        case .unset: "aucune"
        case .low: "basse"
        case .medium: "moyenne"
        case .high: "haute"
        }
    }
}
