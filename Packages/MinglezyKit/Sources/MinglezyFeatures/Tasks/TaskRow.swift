import MinglezyCore
import MinglezyUI
import SwiftUI

/// Texte de l'échéance d'une tâche : « Aujourd'hui », « Demain », « Hier » ou une date courte.
enum TaskDueText {
    static func text(for date: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) { return String(localized: "Aujourd'hui", bundle: .module) }
        if calendar.isDateInTomorrow(date) { return String(localized: "Demain", bundle: .module) }
        if calendar.isDateInYesterday(date) { return String(localized: "Hier", bundle: .module) }
        return date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// L'échéance en toutes lettres pour VoiceOver : « jeudi 12 novembre » plutôt que « jeu. 12 nov. » (D135).
    static func spoken(for date: Date, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) || calendar.isDateInTomorrow(date) || calendar.isDateInYesterday(date) {
            return text(for: date, calendar: calendar)
        }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    static func isOverdue(_ task: TaskItem, calendar: Calendar = .current) -> Bool {
        guard task.status == .todo, let due = task.dueAt else { return false }
        return due < calendar.startOfDay(for: .now)
    }
}

/// L'heure d'une tâche qui a un bloc de temps : « 9:00 » ou « 9:00 à 10:30 » (D128).
enum TaskTimeText {
    static func text(for task: TaskItem, calendar: Calendar = .current) -> String? {
        guard let start = task.startDate(calendar: calendar) else { return nil }
        let startText = start.formatted(date: .omitted, time: .shortened)
        guard let end = task.endDate(calendar: calendar) else { return startText }
        let endText = end.formatted(date: .omitted, time: .shortened)
        return String(localized: "\(startText) à \(endText)", bundle: .module)
    }
}

/// Une ligne de tâche : case à cocher, titre, échéance et indicateurs.
struct TaskRow: View {
    let task: TaskItem
    /// Faux dans le calendrier, où le jour est déjà indiqué par la section.
    var showsDue = true
    /// Le titre de la note d'où vient la tâche, s'il y en a une.
    var originTitle: String?
    let onToggle: () -> Void
    let onOpen: () -> Void

    @AppStorage(TaskRowDensity.key) private var density = TaskRowDensity.standard
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.hidesTaskCheckbox) private var hidesCheckbox

    var body: some View {
        let isDone = task.status == .done
        HStack(spacing: 12) {
            if !hidesCheckbox {
                Button(action: onToggle) {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(isDone ? Color.accentColor : Color.secondary)
                        .frame(minWidth: 44, minHeight: isCompact ? 34 : 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // VoiceOver dit quelle tâche la case termine, et la lit après la tâche elle-même (D135).
                .accessibilityLabel(
                    isDone ? Text("Rouvrir « \(task.title) »", bundle: .module) : Text("Terminer « \(task.title) »", bundle: .module)
                )
                .accessibilitySortPriority(-1)
                .accessibilityIdentifier(isDone ? "task.reopen" : "task.complete")
                .sensoryFeedback(.success, trigger: isDone)
            }

            Button(action: onOpen) {
                HStack(spacing: 8) {
                    if isCompact {
                        compactText(isDone: isDone)
                    } else {
                        comfortableText(isDone: isDone)
                    }
                    Spacer(minLength: 0)
                    // Une tâche signalée porte le drapeau orange de Rappels (D135).
                    if task.isFavorite {
                        Image(systemName: "flag.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                            .accessibilityLabel(Text("Signalée", bundle: .module))
                    }
                    if task.recurrence != nil, !isDone {
                        Image(systemName: "repeat")
                            .foregroundStyle(.readableSecondary)
                            .accessibilityLabel(Text("Se répète", bundle: .module))
                    }
                    if !task.reminders.isEmpty, !isDone {
                        Image(systemName: "bell")
                            .foregroundStyle(.readableSecondary)
                            .accessibilityLabel(Text("Rappel programmé", bundle: .module))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Le titre d'abord, puis l'échéance et les indicateurs : les « ! » de priorité se disent par leur nom (D135).
            .accessibilityLabel(Text(verbatim: spokenRow))
        }
    }

    /// Ce que VoiceOver lit pour la tâche, dans l'ordre de Rappels.
    private var spokenRow: String {
        var parts = [task.title]
        if showsDue, let due = task.dueAt { parts.append(TaskDueText.spoken(for: due)) }
        if let time = TaskTimeText.text(for: task) { parts.append(time) }
        if task.status == .todo {
            switch task.priority {
            case .high: parts.append(String(localized: "Priorité haute", bundle: .module))
            case .medium: parts.append(String(localized: "Priorité moyenne", bundle: .module))
            case .low: parts.append(String(localized: "Priorité basse", bundle: .module))
            case .unset: break
            }
        }
        if task.isFavorite { parts.append(String(localized: "Signalée", bundle: .module)) }
        if task.recurrence != nil, task.status == .todo { parts.append(String(localized: "Se répète", bundle: .module)) }
        if !task.reminders.isEmpty, task.status == .todo { parts.append(String(localized: "Rappel programmé", bundle: .module)) }
        if !task.checklist.isEmpty {
            let progress = task.checklist.progress
            parts.append(String(localized: "\(progress.done) sur \(progress.total)", bundle: .module))
        }
        if let originTitle, !isCompact { parts.append(originTitle) }
        return parts.joined(separator: ", ")
    }

    /// Vrai en réglage compact, sauf en très grand texte : une seule ligne y serait illisible.
    private var isCompact: Bool { density == .compact && !dynamicTypeSize.isAccessibilitySize }

    private func comfortableText(isDone: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if !isDone { priorityMarks }
                Text(task.title)
                    .strikethrough(isDone)
                    .foregroundStyle(isDone ? .secondary : .primary)
                    .adaptiveLineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            if showsDue, let due = task.dueAt {
                // La même taille que le titre : la date se lit aussi vite que la tâche.
                Text(TaskDueText.text(for: due))
                    .foregroundStyle(TaskDueText.isOverdue(task) ? Color.red : .readableSecondary)
                    .accessibilityLabel(Text(TaskDueText.spoken(for: due)))
            }
            if let time = TaskTimeText.text(for: task) {
                Label {
                    Text(time)
                } icon: {
                    Image(systemName: "clock")
                }
                .font(.caption)
                .foregroundStyle(.readableSecondary)
                .accessibilityIdentifier("task.row.time")
            }
            if !task.checklist.isEmpty {
                let progress = task.checklist.progress
                Label {
                    Text("\(progress.done) sur \(progress.total)", bundle: .module)
                } icon: {
                    Image(systemName: "checklist")
                }
                .font(.caption)
                .foregroundStyle(.readableSecondary)
            }
            if let originTitle {
                Label {
                    Text(originTitle)
                } icon: {
                    Image(systemName: "note.text")
                }
                .font(.caption)
                .foregroundStyle(.readableSecondary)
                .adaptiveLineLimit(1)
            }
        }
    }

    /// Le titre sur une ligne, l'échéance et l'avancement de la liste à sa droite (D106).
    private func compactText(isDone: Bool) -> some View {
        HStack(spacing: 8) {
            if !isDone { priorityMarks }
            Text(task.title)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? .secondary : .primary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            if let time = TaskTimeText.text(for: task) {
                Text(time)
                    .font(.subheadline)
                    .foregroundStyle(.readableSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
            if showsDue, let due = task.dueAt {
                Text(TaskDueText.text(for: due))
                    .font(.subheadline)
                    .foregroundStyle(TaskDueText.isOverdue(task) ? Color.red : .readableSecondary)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityLabel(Text(TaskDueText.spoken(for: due)))
            }
            if !task.checklist.isEmpty {
                let progress = task.checklist.progress
                Label {
                    Text("\(progress.done) sur \(progress.total)", bundle: .module)
                } icon: {
                    Image(systemName: "checklist")
                }
                .font(.caption)
                .foregroundStyle(.readableSecondary)
                .lineLimit(1)
                .fixedSize()
            }
        }
    }

    /// La priorité devant le titre, en points d'exclamation de la couleur d'accent, comme dans Rappels : « ! » basse,
    /// « !! » moyenne, « !!! » haute (D135). Le drapeau est réservé aux tâches signalées. VoiceOver dit le nom de la priorité.
    @ViewBuilder
    private var priorityMarks: some View {
        switch task.priority {
        case .high: marks("!!!", spoken: Text("Priorité haute", bundle: .module))
        case .medium: marks("!!", spoken: Text("Priorité moyenne", bundle: .module))
        case .low: marks("!", spoken: Text("Priorité basse", bundle: .module))
        case .unset: EmptyView()
        }
    }

    private func marks(_ symbols: String, spoken: Text) -> some View {
        Text(verbatim: symbols)
            .fontWeight(.semibold)
            .foregroundStyle(Color.accentColor)
            .accessibilityLabel(spoken)
    }
}
