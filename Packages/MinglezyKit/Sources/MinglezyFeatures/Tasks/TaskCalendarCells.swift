import MinglezyCore
import SwiftUI

/// Les cases du mois : numéros, points et titres des tâches (D71, D105).
extension TaskCalendarView {
    /// Le nombre de lignes de titres dans une case. Au-delà, la dernière devient « +n ».
    static let visibleTitles = 2

    func numberStyle(isSelected: Bool, isToday: Bool, isInMonth: Bool) -> Color {
        if isToday { return .white }
        if isSelected { return .accentColor }
        return isInMonth ? .primary : .readableSecondary
    }

    /// Un point par tâche du jour, trois au plus : bleu à faire, rouge en retard, gris fait.
    func taskDots(for tasks: [TaskItem], day: Date) -> some View {
        let isPast = day < calendar.startOfDay(for: .now)
        return HStack(spacing: 3) {
            ForEach(tasks.prefix(3), id: \.id) { task in
                Circle().fill(color(of: task, isPast: isPast)).frame(width: 5, height: 5)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    /// Les titres des tâches du jour sur de petites étiquettes : bleu pour une tâche à faire, rouge si elle est en
    /// retard, gris et barré si elle est faite. Les cases en disent assez pour ne pas avoir à ouvrir chaque jour.
    func taskTitles(for tasks: [TaskItem], day: Date) -> some View {
        let isPast = day < calendar.startOfDay(for: .now)
        let overflows = tasks.count > Self.visibleTitles
        let shown = overflows ? Array(tasks.prefix(Self.visibleTitles - 1)) : tasks
        return VStack(spacing: 2) {
            ForEach(shown, id: \.id) { task in
                let tint = color(of: task, isPast: isPast)
                // Un style de texte, pas une taille fixe : il suit la taille choisie dans les réglages, jusqu'à la limite
                // de la case (D137).
                Text(task.title)
                    .font(.caption2.weight(.medium))
                    .strikethrough(task.status == .done)
                    .lineLimit(1)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, minHeight: 14, alignment: .leading)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 3))
            }
            if overflows {
                Text("+\(tasks.count - shown.count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.readableSecondary)
                    .frame(maxWidth: .infinity, minHeight: 14)
            }
        }
        // Deux titres doivent tenir dans la case : ils grandissent un peu moins que le numéro du jour.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }

    func color(of task: TaskItem, isPast: Bool) -> Color {
        if task.status == .done { return .gray }
        return isPast ? .red : .accentColor
    }

    func accessibilityLabel(for day: Date, tasks: [TaskItem], isToday: Bool) -> Text {
        var label = day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        if isToday { label += ", " + String(localized: "Aujourd'hui", bundle: .module) }
        let openCount = tasks.filter { $0.status == .todo }.count
        if let summary = SpaceCountText.summary(notes: 0, tasks: openCount) { label += ", " + summary }
        return Text(label)
    }

    /// « 2026-11-05 » : sert d'identifiant aux tests d'interface.
    static func identifier(of day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}
