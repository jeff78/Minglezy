import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI

/// Suit les tâches des jours affichés par le calendrier, terminées comprises, limitées à l'espace choisi.
@MainActor
@Observable
final class TaskCalendarModel {
    private(set) var tasksByDay: [Date: [TaskItem]] = [:]
    private var scheduled: [TaskItem] = []
    private var filter: TaskFolderFilter = .all
    private var tree = SpaceTree()
    private var calendar = Calendar.current

    func observe(_ repository: TaskRepository, from start: Date, to end: Date, calendar: Calendar) async {
        self.calendar = calendar
        do {
            for try await tasks in repository.observeScheduled(from: start, to: end) {
                scheduled = tasks
                rebuild()
            }
        } catch {}
    }

    /// Change l'espace choisi sans relire la base : les tâches du mois sont déjà là.
    func apply(filter: TaskFolderFilter, tree: SpaceTree) {
        self.filter = filter
        self.tree = tree
        rebuild()
    }

    private func rebuild() {
        tasksByDay = TaskCalendar.tasksByDay(scheduled.filter { filter.includes($0, in: tree) }, calendar: calendar)
    }
}

/// Le calendrier des tâches : un mois en grille, des points sur les jours qui ont des tâches,
/// et sous la grille les tâches du jour touché.
struct TaskCalendarView: View {
    let services: AppServices
    /// L'espace choisi dans les puces de l'onglet : les points et la liste du jour ne montrent que ses tâches.
    let filter: TaskFolderFilter
    let tree: SpaceTree

    @State private var model = TaskCalendarModel()
    @State private var origins = OriginTitleModel()
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var showsMonthPicker = false
    @State private var editing: Editing?
    @State private var moving: MoveTarget?
    @Environment(TasksContext.self) private var context: TasksContext?

    /// Le filtre et les espaces vont ensemble : l'un ou l'autre qui change refait les jours.
    private struct Scope: Equatable {
        let filter: TaskFolderFilter
        let tree: SpaceTree
    }

    /// La tâche ouverte dans la feuille, existante ou toute neuve.
    private struct Editing: Identifiable {
        let task: TaskItem
        let isNew: Bool
        var id: UUID { task.id }
    }

    private var calendar: Calendar { .current }

    /// La police des dates du calendrier : le mois et le jour choisi.
    private static let dateFont = Font.title3.weight(.semibold)

    var body: some View {
        let days = TaskCalendar.gridDays(containing: selectedDay, calendar: calendar)
        let tasks = model.tasksByDay[selectedDay] ?? []
        List {
            Section {
                VStack(spacing: 6) {
                    header
                    weekdayNames
                    grid(of: days)
                }
                .padding(.vertical, 4)
                .simultaneousGesture(monthSwipe)
            }

            Section {
                if tasks.isEmpty {
                    Text("Aucune tâche ce jour-là.", bundle: .module)
                        .foregroundStyle(.readableSecondary)
                }
                ForEach(tasks) { task in row(for: task) }
                QuickAddTaskRow(spaceId: filter.spaceId, dueAt: selectedDay, identifier: "calendar.quickAdd", services: services)
            } header: {
                // La même taille que le mois au-dessus : c'est le même genre d'information.
                Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(Self.dateFont)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }
        }
        .contentMargins(.bottom, 80, for: .scrollContent)
        .onChange(of: Scope(filter: filter, tree: tree), initial: true) { _, scope in
            model.apply(filter: scope.filter, tree: scope.tree)
        }
        // Le bouton plus de l'onglet crée la tâche au jour touché. La liste, elle, ne donne pas de jour.
        .onChange(of: selectedDay, initial: true) { _, day in
            context?.calendarDay = day
        }
        .onDisappear { context?.calendarDay = nil }
        .sheet(isPresented: $showsMonthPicker) {
            CalendarMonthPickerSheet(current: selectedDay) { goTo(month: $0) }
        }
        .task { await origins.observe(services.notes) }
        .task(id: days.first) {
            guard let first = days.first, let last = days.last,
                let end = calendar.date(byAdding: .day, value: 1, to: last)
            else { return }
            await model.observe(services.tasks, from: first, to: end, calendar: calendar)
        }
        .moveSheet($moving, services: services)
        .sheet(item: $editing) { target in
            TaskEditorScreen(task: target.task, services: services, isNew: target.isNew)
        }
    }

    // MARK: - Mois

    private var header: some View {
        HStack(spacing: 4) {
            // Un appui sur le mois ouvre le choix du mois et de l'année : bien plus court que les flèches pour changer d'année.
            Button {
                showsMonthPicker = true
            } label: {
                HStack(spacing: 4) {
                    Text(selectedDay.formatted(.dateTime.month(.wide).year()))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(Self.dateFont)
                .foregroundStyle(.primary)
                .frame(minHeight: Metrics.minimumTapTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(Text("Choisir un mois et une année", bundle: .module))
            .accessibilityIdentifier("calendar.month")
            Spacer(minLength: 8)
            if !calendar.isDateInToday(selectedDay) {
                Button {
                    selectedDay = calendar.startOfDay(for: .now)
                } label: {
                    Text("Aujourd'hui", bundle: .module)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .accessibilityIdentifier("calendar.today")
            }
            monthButton(-1, symbol: "chevron.left", label: Text("Mois précédent", bundle: .module))
            monthButton(1, symbol: "chevron.right", label: Text("Mois suivant", bundle: .module))
        }
    }

    private func monthButton(_ delta: Int, symbol: String, label: Text) -> some View {
        Button {
            shiftMonth(by: delta)
        } label: {
            Image(systemName: symbol)
                .frame(minWidth: Metrics.minimumTapTarget, minHeight: Metrics.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityLabel(label)
    }

    /// Un balayage horizontal change de mois. Un geste surtout vertical reste celui de la liste.
    private var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                guard abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
                shiftMonth(by: value.translation.width < 0 ? 1 : -1)
            }
    }

    /// Passe au mois voisin et choisit le jour affiché : aujourd'hui s'il est dans ce mois, sinon le premier.
    private func shiftMonth(by delta: Int) {
        guard let target = calendar.date(byAdding: .month, value: delta, to: selectedDay) else { return }
        goTo(month: target)
    }

    /// Affiche le mois de `target`, avec la même règle que les flèches pour le jour choisi.
    private func goTo(month target: Date) {
        if calendar.isDate(target, equalTo: .now, toGranularity: .month) {
            selectedDay = calendar.startOfDay(for: .now)
        } else {
            selectedDay = calendar.dateInterval(of: .month, for: target)?.start ?? calendar.startOfDay(for: target)
        }
    }

    // MARK: - Grille

    private var weekdayNames: some View {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let shift = calendar.firstWeekday - 1
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { index in
                Text(symbols[(index + shift) % 7])
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.readableSecondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private func grid(of days: [Date]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(days, id: \.self) { day in cell(for: day) }
        }
    }

    private func cell(for day: Date) -> some View {
        let tasks = model.tasksByDay[day] ?? []
        let isSelected = day == selectedDay
        let isToday = calendar.isDateInToday(day)
        let isInMonth = calendar.isDate(day, equalTo: selectedDay, toGranularity: .month)
        return Button {
            selectedDay = day
        } label: {
            VStack(spacing: 3) {
                Text(calendar.component(.day, from: day), format: .number)
                    .font(.body.weight(isToday ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(numberStyle(isSelected: isSelected, isToday: isToday, isInMonth: isInMonth))
                    .frame(width: 34, height: 34)
                    .background {
                        if isSelected {
                            Circle().fill(Color.accentColor)
                        } else if isToday {
                            Circle().stroke(Color.accentColor, lineWidth: 1.5)
                        }
                    }
                dots(for: tasks, day: day)
            }
            .frame(maxWidth: .infinity, minHeight: Metrics.minimumTapTarget + 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: day, tasks: tasks, isToday: isToday))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("calendar.day.\(Self.identifier(of: day, calendar: calendar))")
    }

    private func numberStyle(isSelected: Bool, isToday: Bool, isInMonth: Bool) -> Color {
        if isSelected { return .white }
        if isToday { return .accentColor }
        return isInMonth ? .primary : .readableSecondary
    }

    /// Jusqu'à trois points : bleu pour une tâche à faire, rouge si elle est en retard, gris si elle est faite.
    private func dots(for tasks: [TaskItem], day: Date) -> some View {
        let isPast = day < calendar.startOfDay(for: .now)
        return HStack(spacing: 3) {
            ForEach(Array(tasks.prefix(3)), id: \.id) { task in
                Circle()
                    .fill(color(of: task, isPast: isPast))
                    .frame(width: 6, height: 6)
            }
        }
        .frame(height: 6)
    }

    private func color(of task: TaskItem, isPast: Bool) -> Color {
        if task.status == .done { return .gray }
        return isPast ? .red : .accentColor
    }

    private func accessibilityLabel(for day: Date, tasks: [TaskItem], isToday: Bool) -> Text {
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

    // MARK: - Tâches du jour

    private func row(for task: TaskItem) -> some View {
        TaskRow(
            task: task,
            showsDue: false,
            originTitle: origins.title(for: task),
            onToggle: { Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) } },
            onOpen: { editing = Editing(task: task, isNew: false) }
        )
        .taskActions(task, services: services, moving: $moving)
    }
}
