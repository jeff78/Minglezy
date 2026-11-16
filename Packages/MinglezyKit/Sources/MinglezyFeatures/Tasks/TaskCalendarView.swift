import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI

/// Suit les tâches des jours affichés par le calendrier, terminées comprises, limitées à l'espace choisi.
@MainActor
@Observable
final class TaskCalendarModel {
    /// Les tâches de chaque jour, à leur échéance.
    private(set) var tasksByDay: [Date: [TaskItem]] = [:]
    /// Les prochaines fois des tâches qui se répètent, calculées jour par jour (D109). Ce ne sont pas des tâches en base.
    private(set) var projectedByDay: [Date: [TaskItem]] = [:]
    private var scheduled: [TaskItem] = []
    private var filter: TaskFolderFilter = .all
    private var tree = SpaceTree()
    private var calendar = Calendar.current
    private var window: (start: Date, end: Date)?

    func observe(_ repository: TaskRepository, from start: Date, to end: Date, calendar: Calendar) async {
        self.calendar = calendar
        window = (start, end)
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

    /// Les tâches et les prochaines fois d'un jour, pour les points et les titres des cases.
    func everything(on day: Date) -> [TaskItem] {
        (tasksByDay[day] ?? []) + (projectedByDay[day] ?? [])
    }

    /// La vraie tâche derrière une prochaine fois : c'est elle qu'on ouvre.
    func task(id: UUID) -> TaskItem? {
        scheduled.first { $0.id == id }
    }

    private func rebuild() {
        let kept = scheduled.filter { filter.includes($0, in: tree) }
        tasksByDay = TaskCalendar.tasksByDay(kept, calendar: calendar)
        if let window {
            projectedByDay = TaskCalendar.projectedOccurrences(of: kept, from: window.start, to: window.end, calendar: calendar)
        } else {
            projectedByDay = [:]
        }
    }
}

/// Le calendrier des tâches : une grille fixe en haut, la semaine ou le mois selon le style choisi (D103), et dessous les tâches
/// du jour touché. Seule la liste du jour défile : c'est ce qui permet de déposer une tâche sur un jour (D102), car une case
/// posée dans une liste ne reçoit pas les dépôts.
struct TaskCalendarView: View {
    let services: AppServices
    /// L'espace choisi dans les puces de l'onglet : les points et la liste du jour ne montrent que ses tâches.
    let filter: TaskFolderFilter
    let tree: SpaceTree
    /// Le choix de plusieurs tâches à supprimer, tenu par l'onglet (D110).
    let selecting: SelectionModel
    @State private var model = TaskCalendarModel()
    @State private var origins = OriginTitleModel()
    /// Les événements du Calendrier d'Apple pour le jour touché (D128).
    @State private var events = DayEventsModel()
    @State var selectedDay = Calendar.current.startOfDay(for: .now)
    @State var showsMonthPicker = false
    @State private var editing: Editing?
    @State private var moving: MoveTarget?
    @AppStorage(CalendarStyle.key) var style = CalendarStyle.standard
    @AppStorage(CalendarStyle.expandedKey) var monthExpanded = false
    @AppStorage(CalendarTaskDisplay.key) var display = CalendarTaskDisplay.standard
    /// Vrai tant que le clavier est ouvert, par exemple pour la saisie rapide : la grille se réduit à la semaine, sinon elle
    /// cacherait toute la liste du jour.
    @State var keyboardIsUp = false
    /// L'avancée de la grille pendant que le doigt la replie ou l'ouvre (0 le mois entier, 1 la semaine). Absente au repos : la
    /// grille suit alors `monthExpanded`.
    @State var liveFold: CGFloat?
    @Environment(TasksContext.self) private var context: TasksContext?
    /// « Réduire les animations » : le mois s'ouvre et se replie sans glisser (D137).
    @Environment(\.accessibilityReduceMotion) var reduceMotion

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

    var calendar: Calendar { .current }

    /// La hauteur d'une case : plus haute avec les titres des tâches, plus basse avec les points (D105).
    var cellHeight: CGFloat { display.cellHeight }

    /// Le repli du mois, sans mouvement quand l'iPhone demande de réduire les animations.
    var foldAnimation: Animation? { reduceMotion ? nil : .snappy }

    /// La police des dates du calendrier : le mois et le jour choisi.
    static let dateFont = Font.title3.weight(.semibold)

    var body: some View {
        // Les tâches sont lues pour tout le mois affiché, même quand seule la semaine l'est : ouvrir le mois est instantané.
        let days = TaskCalendar.gridDays(containing: selectedDay, calendar: calendar)
        let tasks = model.tasksByDay[selectedDay] ?? []
        let projected = model.projectedByDay[selectedDay] ?? []
        let openTasks = tasks.filter { $0.status == .todo }
        let doneTasks = tasks.filter { $0.status == .done }
        VStack(spacing: 0) {
            monthCard(days)
            dayList(open: openTasks, projected: projected, done: doneTasks, isEmpty: tasks.isEmpty && projected.isEmpty)
                // Le doigt qui fait défiler la liste replie ou ouvre la grille au fil de son mouvement (D104).
                .background(
                    ListFoldDriver(
                        distance: CGFloat(max(days.count / 7 - 1, 0)) * cellHeight,
                        progress: foldProgress,
                        isEnabled: !keyboardIsUp,
                        onChange: { liveFold = $0 },
                        onEnd: { open in
                            withAnimation(foldAnimation) {
                                monthExpanded = open
                                liveFold = nil
                            }
                        }))
        }
        .background(Color(.systemGroupedBackground))
        .animation(foldAnimation, value: keyboardIsUp)
        // Les tâches du jour touché sont celles que « Tout sélectionner » prend. Changer de jour ou de filtre vide le choix :
        // on ne supprime jamais ce qu'on ne voit plus (D110).
        .onChange(of: (openTasks + doneTasks).map(\.id), initial: true) { _, ids in
            selecting.visibleIds = ids
        }
        .onChange(of: selectedDay) { _, _ in selecting.selection = [] }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardIsUp = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardIsUp = false }
        // Le style « Mois » s'ouvre toujours sur le mois entier, même si on l'a replié la dernière fois.
        .onChange(of: style, initial: true) { _, style in
            if style == .month { monthExpanded = true }
        }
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
        // Minuit, un changement de fuseau ou d'heure : si le jour choisi était « aujourd'hui », il le reste (D147).
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            let today = Calendar.current.startOfDay(for: .now)
            if selectedDay < today, Calendar.current.dateComponents([.day], from: selectedDay, to: today).day == 1 {
                selectedDay = today
            } else {
                selectedDay = Calendar.current.startOfDay(for: selectedDay)
            }
        }
        .task(id: selectedDay) { events.load(day: selectedDay, provider: services.calendarEvents) }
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

    /// La grille : l'entête, les jours de la semaine, la semaine ou le mois, et le bouton qui ouvre le mois.
    func monthCard(_ days: [Date]) -> some View {
        VStack(spacing: 6) {
            header
                .padding(.horizontal, 16)
            weekdayNames
            foldingGrid(of: days)
            if style == .weekThenMonth { expandButton }
        }
        .padding(.vertical, 4)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 26))
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .simultaneousGesture(monthSwipe)
    }

    /// Les tâches ouvertes du jour, glissables, puis la ligne d'ajout rapide.
    @ViewBuilder
    private func dayRows(open openTasks: [TaskItem], projected: [TaskItem], isEmpty: Bool) -> some View {
        if isEmpty {
            Text("Aucune tâche ce jour-là.", bundle: .module)
                .foregroundStyle(.readableSecondary)
        }
        // Un appui long sur une tâche ouverte la soulève : on range les tâches du jour comme on veut (D101). Les prochaines fois et la
        // ligne d'ajout sont dans le même `ForEach` : lâchée dessus, une tâche passe en dernière (`TaskReordering.Entry`).
        ForEach(TaskReordering.entries(of: openTasks, trailing: projected)) { entry in
            switch entry.kind {
            case .task(let task):
                if selecting.isSelecting {
                    row(for: task, selectable: true)
                } else {
                    row(for: task).draggableTask(task)
                }
            case .trailing(let occurrence):
                // Les prochaines fois d'une tâche qui se répète : pas de case, pas de glissement, on ouvre la tâche d'origine (D109).
                projectedRow(for: occurrence)
            case .addRow:
                // Grisée pendant le choix, mais gardée : retirer la ligne alors qu'elle a le clavier fait planter la liste.
                QuickAddTaskRow(spaceId: filter.spaceId, dueAt: selectedDay, identifier: "calendar.quickAdd", services: services)
                    .disabled(selecting.isSelecting)
                    .opacity(selecting.isSelecting ? 0.4 : 1)
            }
        }
        .onMove { source, destination in
            TaskReordering.move(openTasks, from: source, to: destination, services: services)
        }
        .dropDestination(for: TaskDragItem.self) { items, destination in
            TaskReordering.drop(items, into: openTasks, at: destination, services: services)
        }
    }

    /// Les tâches du jour touché : les ouvertes, la ligne d'ajout, puis les terminées. Seule cette partie défile.
    func dayList(open openTasks: [TaskItem], projected: [TaskItem], done doneTasks: [TaskItem], isEmpty: Bool) -> some View {
        List {
            Section {
                dayRows(open: openTasks, projected: projected, isEmpty: isEmpty)
            } header: {
                // La même taille que le mois au-dessus : c'est le même genre d'information.
                Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(Self.dateFont)
                    .foregroundStyle(.primary)
                    .textCase(nil)
            }

            CalendarEventsSection(model: events) {
                Task { await events.requestAccess(day: selectedDay, provider: services.calendarEvents) }
            }

            // Comme dans la liste et dans les dossiers : une tâche terminée passe sous « Terminées », barrée, et revient
            // parmi les autres dès qu'on la rouvre (D100).
            if !doneTasks.isEmpty {
                Section {
                    ForEach(doneTasks) { task in row(for: task, selectable: selecting.isSelecting) }
                } header: {
                    Text("Terminées", bundle: .module)
                }
            }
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
                    // « noviembre de 2026 » ne tient pas toujours à côté des flèches : il passe d'abord un peu plus petit,
                    // puis au nom court du mois (« nov 2026 »), plutôt que d'être coupé (L4).
                    ViewThatFits(in: .horizontal) {
                        Text(selectedDay.formatted(.dateTime.month(.wide).year())).lineLimit(1)
                        Text(selectedDay.formatted(.dateTime.month(.wide).year()))
                            .lineLimit(1)
                            .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        Text(selectedDay.formatted(.dateTime.month(.abbreviated).year()))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .accessibilityLabel(Text(selectedDay.formatted(.dateTime.month(.wide).year())))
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
            monthButton(
                -1, symbol: "chevron.left",
                label: showsMonth ? Text("Mois précédent", bundle: .module) : Text("Semaine précédente", bundle: .module))
            monthButton(
                1, symbol: "chevron.right",
                label: showsMonth ? Text("Mois suivant", bundle: .module) : Text("Semaine suivante", bundle: .module))
        }
        // Le mois reste lisible en entier aux plus grandes tailles, au lieu de se couper en « novemb… » (D137).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func monthButton(_ delta: Int, symbol: String, label: Text) -> some View {
        Button {
            shift(by: delta)
        } label: {
            Image(systemName: symbol)
                .frame(minWidth: Metrics.minimumTapTarget, minHeight: Metrics.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityLabel(label)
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
        // La même limite que les cases : les initiales ne deviennent pas plus grandes que les numéros (D137).
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }

    private func grid(of days: [Date], keeping row: Int? = nil, fade: CGFloat = 0) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                // Pendant le repli, les lignes qui s'en vont s'effacent et celle du jour touché reste.
                cell(for: day).opacity(row == nil || index / 7 == row ? 1 : 1 - fade)
            }
        }
    }

    /// La grille qui se replie ou s'ouvre au fil du doigt (D104) : le mois entier se resserre jusqu'à la ligne du jour touché.
    /// Au repos, repliée, elle n'affiche que la semaine : les autres jours n'existent plus pour VoiceOver ni pour les tests.
    @ViewBuilder
    private func foldingGrid(of days: [Date]) -> some View {
        let progress = foldProgress
        if progress >= 1 {
            grid(of: week(in: days))
        } else {
            let rows = max(days.count / 7, 1)
            let selectedRow = days.firstIndex(of: selectedDay).map { $0 / 7 } ?? 0
            grid(of: days, keeping: selectedRow, fade: min(1, progress * 1.6))
                .offset(y: -CGFloat(selectedRow) * cellHeight * progress)
                .frame(height: cellHeight * (1 + CGFloat(rows - 1) * (1 - progress)), alignment: .top)
                .clipped()
        }
    }

    /// Une case du mois, à la façon d'un agenda : le numéro du jour, puis le titre des tâches du jour (D71).
    private func cell(for day: Date) -> some View {
        let tasks = model.everything(on: day)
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
                Group {
                    if display == .titles { taskTitles(for: tasks, day: day) } else { taskDots(for: tasks, day: day) }
                }
                .opacity(isInMonth ? 1 : 0.45)
                Spacer(minLength: 0)
            }
            .padding(.top, 4)
            .padding(.horizontal, 1)
            // Le texte grandit avec les réglages de l'iPhone, mais pas au point de vider la case.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(maxWidth: .infinity, minHeight: cellHeight, maxHeight: cellHeight, alignment: .top)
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

    @ViewBuilder
    private func row(for task: TaskItem, selectable: Bool = false) -> some View {
        let row = TaskRow(
            task: task,
            showsDue: false,
            originTitle: origins.title(for: task),
            onToggle: { Task { try? await services.tasks.setDone(task.status == .todo, id: task.id) } },
            onOpen: { editing = Editing(task: task, isNew: false) }
        )
        if selectable {
            row.selectable(task.id, in: selecting)
        } else {
            row.taskActions(task, services: services, moving: $moving)
        }
    }

    /// Une prochaine fois d'une tâche qui se répète, d'un jour où elle n'existe pas encore en base (D109). Elle ne se coche pas :
    /// terminer la tâche fait passer la vraie à sa prochaine échéance. Un toucher ouvre la vraie tâche.
    private func projectedRow(for occurrence: TaskItem) -> some View {
        TaskRow(task: occurrence, showsDue: false, originTitle: origins.title(for: occurrence), onToggle: {}, onOpen: {})
            .allowsHitTesting(false)
            .opacity(0.6)
            .contentShape(Rectangle())
            .onTapGesture {
                if let real = model.task(id: occurrence.id) { editing = Editing(task: real, isNew: false) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(occurrence.title))
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(Text("Prochaine fois d'une tâche qui se répète. Ouvre la tâche.", bundle: .module))
            .accessibilityIdentifier("calendar.projected.\(occurrence.id.uuidString)")
    }
}
