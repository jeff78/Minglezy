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
                .accessibilityLabel(isDone ? Text("Rouvrir la tâche", bundle: .module) : Text("Terminer la tâche", bundle: .module))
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
                    if task.isFavorite {
                        Image(systemName: "star.fill")
                            .foregroundStyle(.yellow)
                            .accessibilityLabel(Text("Favori", bundle: .module))
                    }
                    if !isDone {
                        priorityFlag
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
        }
    }

    /// Vrai en réglage compact, sauf en très grand texte : une seule ligne y serait illisible.
    private var isCompact: Bool { density == .compact && !dynamicTypeSize.isAccessibilitySize }

    private func comfortableText(isDone: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(task.title)
                .strikethrough(isDone)
                .foregroundStyle(isDone ? .secondary : .primary)
                .adaptiveLineLimit(2)
                .multilineTextAlignment(.leading)
            if showsDue, let due = task.dueAt {
                // La même taille que le titre : la date se lit aussi vite que la tâche.
                Text(TaskDueText.text(for: due))
                    .foregroundStyle(TaskDueText.isOverdue(task) ? Color.red : .readableSecondary)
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

    /// Un drapeau par priorité, sans libellé : rouge pour haute, orange pour moyenne, bleu pour basse, aucun sans priorité.
    /// Le nom de la priorité reste dit par VoiceOver (D100).
    @ViewBuilder
    private var priorityFlag: some View {
        switch task.priority {
        case .high: flag(color: .red, spoken: Text("Priorité haute", bundle: .module))
        case .medium: flag(color: .orange, spoken: Text("Priorité moyenne", bundle: .module))
        case .low: flag(color: .blue, spoken: Text("Priorité basse", bundle: .module))
        case .unset: EmptyView()
        }
    }

    private func flag(color: Color, spoken: Text) -> some View {
        Image(systemName: "flag.fill")
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .accessibilityLabel(spoken)
    }
}
