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

/// Une ligne de tâche : case à cocher, titre, échéance et indicateurs.
struct TaskRow: View {
    let task: TaskItem
    /// Faux dans le calendrier, où le jour est déjà indiqué par la section.
    var showsDue = true
    /// Le titre de la note d'où vient la tâche, s'il y en a une.
    var originTitle: String?
    let onToggle: () -> Void
    let onOpen: () -> Void

    var body: some View {
        let isDone = task.status == .done
        HStack(spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isDone ? Color.accentColor : Color.secondary)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isDone ? Text("Rouvrir la tâche", bundle: .module) : Text("Terminer la tâche", bundle: .module))
            .sensoryFeedback(.success, trigger: isDone)

            Button(action: onOpen) {
                HStack(spacing: 8) {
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
                    Spacer(minLength: 0)
                    if task.isFavorite {
                        Image(systemName: "star.fill")
                            .foregroundStyle(.yellow)
                            .accessibilityLabel(Text("Favori", bundle: .module))
                    }
                    if !isDone {
                        priorityBadge
                    }
                    if task.recurrence != nil, !isDone {
                        Image(systemName: "repeat")
                            .foregroundStyle(.readableSecondary)
                            .accessibilityLabel(Text("Se répète", bundle: .module))
                    }
                    if task.reminderAt != nil, !isDone {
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

    /// Un drapeau par priorité : rouge pour haute, orange pour moyenne, bleu pour basse, aucun sans priorité.
    @ViewBuilder
    private var priorityBadge: some View {
        switch task.priority {
        case .high: flag(Text("Haute", bundle: .module), color: .red, spoken: Text("Priorité haute", bundle: .module))
        case .medium: flag(Text("Moyenne", bundle: .module), color: .orange, spoken: Text("Priorité moyenne", bundle: .module))
        case .low: flag(Text("Basse", bundle: .module), color: .blue, spoken: Text("Priorité basse", bundle: .module))
        case .unset: EmptyView()
        }
    }

    private func flag(_ name: Text, color: Color, spoken: Text) -> some View {
        Label {
            name
        } icon: {
            Image(systemName: "flag.fill")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(color)
        .accessibilityLabel(spoken)
    }
}
