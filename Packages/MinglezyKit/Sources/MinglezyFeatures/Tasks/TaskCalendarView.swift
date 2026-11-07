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

/// Le calendrier des tâches : un mois en grille avec le titre des tâches dans chaque case, comme un agenda,
/// et sous la grille les tâches du jour touché. La grille est fixe en haut et seule la liste du jour défile : c'est ce qui permet
/// de déposer une tâche sur un jour (D102), car une case posée dans une liste ne reçoit pas les dépôts.
struct TaskCalendarView: View {
    let services: AppServices
    /// L'espace choisi dans les puces de l'onglet : les points et la liste du jour ne montrent que ses tâches.
    let filter: TaskFolderFilter
    let tree: SpaceTree
    /// Le filtre par dossier, au-dessus de la grille, sous le titre.
    var filterRow = AnyView(EmptyView())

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
        let openTasks = tasks.filter { $0.status == .todo }
        let doneTasks = tasks.filter { $0.status == .done }
        VStack(spacing: 0) {
            filterRow
                .padding(.horizontal, 20)
            VStack(spacing: 6) {
                header
                    .padding(.horizontal, 16)
                weekdayNames
                grid(of: days)
            }
            .padding(.vertical, 4)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .simultaneousGesture(monthSwipe)
            dayList(open: openTasks, done: doneTasks, isEmpty: tasks.isEmpty)
        }
        .background(Color(.systemGroupedBackground))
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

    /// Les tâches du jour touché : les ouvertes, la ligne d'ajout, puis les terminées. Seule cette partie défile.
    private func dayList(open openTasks: [TaskItem], done doneTasks: [TaskItem], isEmpty: Bool) -> some View {
        List {
            Section {
                if isEmpty {
                    Text("Aucune tâche ce jour-là.", bundle: .module)
                        .foregroundStyle(.readableSecondary)
                }
                // Un appui long sur une tâche ouverte la soulève : on range les tâches du jour comme on veut (D101).
                ForEach(openTasks) { task in row(for: task).draggableTask(task) }
                    .onMove { source, destination in
                        TaskReordering.move(openTasks, from: source, to: destination, services: services)
                    }
                    .dropDestination(for: TaskDragItem.self) { items, destination in
                        TaskReordering.drop(items, into: openTasks, at: destination, services: services)
                    }
                QuickAddTaskRow(spaceId: filter.spaceId, dueAt: selectedDay, identifier: "calendar.quickAdd", services: services)
            } header: {
                // La même taille que le mois au-dessus : c'est le même genre d'information.
                Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(Self.dateFont)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }

            // Comme dans la liste et dans les dossiers : une tâche terminée passe sous « Terminées », barrée, et revient
            // parmi les autres dès qu'on la rouvre (D100).
            if !doneTasks.isEmpty {
                Section {
                    ForEach(doneTasks) { task in row(for: task) }
                } header: {
                    Text("Terminées", bundle: .module)
                }
            }
        }
        .contentMargins(.bottom, 80, for: .scrollContent)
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
        // De l'air avant la première ligne de séparation : collée au texte, elle fausse la mesure du contraste.
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }

    private func grid(of days: [Date]) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(days, id: \.self) { day in cell(for: day) }
        }
    }

    /// Une case du mois, à la façon d'un agenda : le numéro du jour, puis le titre des tâches du jour (D71).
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
                    .font(.footnote.weight(isToday || isSelected ? .bold : .regular))
                    .monospacedDigit()
                    .foregroundStyle(numberStyle(isSelected: isSelected, isToday: isToday, isInMonth: isInMonth))
                    .frame(width: 26, height: 26)
                    .background {
                        if isToday {
                            Circle().fill(Color.accentColor)
                        } else if isSelected {
                            Circle().fill(Color.accentColor.opacity(0.18))
                        }
                    }
                taskTitles(for: tasks, day: day)
                    .opacity(isInMonth ? 1 : 0.45)
                Spacer(minLength: 0)
            }
            .padding(.top, 4)
            .padding(.horizontal, 1)
            // Le texte grandit avec les réglages de l'iPhone, mais pas au point de vider la case.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(maxWidth: .infinity, minHeight: Self.cellHeight, maxHeight: Self.cellHeight, alignment: .top)
            .background(isSelected ? Color.accentColor.opacity(0.07) : Color.clear)
            .overlay(alignment: .top) {
                Rectangle().fill(Color(.separator).opacity(0.6)).frame(height: 0.5)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel(for: day, tasks: tasks, isToday: isToday))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("calendar.day.\(Self.identifier(of: day, calendar: calendar))")
        .modifier(DayDropTarget(day: day, services: services))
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

extension TaskCalendarView {
    private static let cellHeight: CGFloat = 64
    /// Le nombre de lignes de titres dans une case. Au-delà, la dernière devient « +n ».
    private static let visibleTitles = 2

    private func numberStyle(isSelected: Bool, isToday: Bool, isInMonth: Bool) -> Color {
        if isToday { return .white }
        if isSelected { return .accentColor }
        return isInMonth ? .primary : .readableSecondary
    }

    /// Les titres des tâches du jour sur de petites étiquettes : bleu pour une tâche à faire, rouge si elle est en
    /// retard, gris et barré si elle est faite. Les cases en disent assez pour ne pas avoir à ouvrir chaque jour.
    private func taskTitles(for tasks: [TaskItem], day: Date) -> some View {
        let isPast = day < calendar.startOfDay(for: .now)
        let overflows = tasks.count > Self.visibleTitles
        let shown = overflows ? Array(tasks.prefix(Self.visibleTitles - 1)) : tasks
        return VStack(spacing: 2) {
            ForEach(shown, id: \.id) { task in
                let tint = color(of: task, isPast: isPast)
                Text(task.title)
                    .font(.system(size: 10, weight: .medium))
                    .strikethrough(task.status == .done)
                    .lineLimit(1)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, minHeight: 14, alignment: .leading)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 3))
            }
            if overflows {
                Text("+\(tasks.count - shown.count)")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.readableSecondary)
                    .frame(maxWidth: .infinity, minHeight: 14)
            }
        }
        .accessibilityHidden(true)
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
}
