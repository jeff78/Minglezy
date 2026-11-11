import Foundation
import MinglezyCore
import Observation

/// État d'une tâche en cours d'édition, avec enregistrement automatique.
///
/// Comme pour les notes, rien n'est écrit en base tant que le titre est vide, et une tâche
/// dont on efface le titre part à la corbeille quand on quitte l'écran.
@MainActor
@Observable
final class TaskEditorModel {
    var title: String { didSet { if title != oldValue { markDirty() } } }
    var details: String { didSet { if details != oldValue { markDirty() } } }
    var priority: TaskItem.Priority { didSet { if priority != oldValue { markDirty() } } }
    var dueDate: Date? {
        didSet {
            guard dueDate != oldValue else { return }
            // Une tâche qui revient a toujours une échéance : sans elle, il n'y a rien à faire avancer.
            if dueDate == nil {
                recurrence = nil
                // Une heure sans jour ne dit rien (D128).
                startMinute = nil
                durationMinutes = nil
            }
            markDirty()
        }
    }
    var recurrence: Recurrence? {
        didSet {
            guard recurrence != oldValue else { return }
            // Une règle personnalisée précise un rythme : elle ne survit pas à un autre rythme ou à « Jamais » (D145).
            recurrenceRule = recurrence.flatMap { recurrenceRule?.normalized(for: $0) }
            markDirty()
        }
    }
    /// La répétition personnalisée (D145), `nil` pour une répétition simple.
    var recurrenceRule: RecurrenceRule? { didSet { if recurrenceRule != oldValue { markDirty() } } }
    var reminderDate: Date? { didSet { if reminderDate != oldValue { markDirty() } } }
    /// Les rappels en plus du premier, quatre au plus (D128).
    var extraReminders: [Date] { didSet { if extraReminders != oldValue { markDirty() } } }
    /// L'heure de début, en minutes depuis minuit le jour de l'échéance (D128).
    var startMinute: Int? { didSet { if startMinute != oldValue { markDirty() } } }
    var durationMinutes: Int? { didSet { if durationMinutes != oldValue { markDirty() } } }
    /// Les éléments de la liste de la tâche (D65).
    var checklist: [ChecklistItem] { didSet { if checklist != oldValue { markDirty() } } }
    /// La note liée à la tâche : celle d'où elle vient, ou celle qu'on lui a ajoutée (D65).
    var sourceNoteId: UUID? { didSet { if sourceNoteId != oldValue { markDirty() } } }
    /// L'espace où la tâche est rangée.
    var spaceId: UUID? { didSet { if spaceId != oldValue { markDirty() } } }
    /// Vrai quand l'utilisateur veut un rappel mais que les notifications sont refusées.
    var showsPermissionAlert = false

    @ObservationIgnored private var task: TaskItem
    /// La tâche telle que la base la gardait à l'ouverture ou au dernier enregistrement, pour repérer une modification
    /// venue d'ailleurs. `nil` pour une tâche neuve.
    @ObservationIgnored private var known: TaskItem?
    @ObservationIgnored private var isPersisted: Bool
    @ObservationIgnored private var isDirty = false
    @ObservationIgnored private var isDeleted = false
    /// Vrai pour une tâche neuve tant qu'on n'a pas touché « Ajouter » : rien n'est écrit en base, et « Annuler » ne laisse
    /// aucune trace (D131).
    @ObservationIgnored private var defersSaving: Bool
    /// Vrai quand une tâche neuve a été abandonnée avec « Annuler ».
    @ObservationIgnored private var isDiscarded = false
    /// Vrai pendant qu'on affiche ce qui a changé ailleurs : ce n'est pas une modification à enregistrer.
    @ObservationIgnored private var isAdopting = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let saves = SaveQueue()
    @ObservationIgnored private let services: AppServices

    init(task: TaskItem, services: AppServices, isNew: Bool) {
        self.task = task
        self.known = isNew ? nil : task
        self.services = services
        self.isPersisted = !isNew
        self.defersSaving = isNew
        // Une tâche neuve déjà remplie, par exemple depuis une note, doit être enregistrée même si on n'y touche pas.
        self.isDirty = isNew && !task.title.isEmpty
        self.title = task.title
        self.details = task.details
        self.priority = task.priority
        self.dueDate = task.dueAt
        self.recurrence = task.recurrence
        self.recurrenceRule = task.recurrenceRule
        // Des rappels en plus sans premier rappel (deux appareils qui se sont croisés) : le premier de la liste prend la tête.
        var extras = task.extraReminders
        var first = task.reminderAt
        if first == nil, !extras.isEmpty { first = extras.removeFirst() }
        self.reminderDate = first
        self.extraReminders = extras
        self.startMinute = task.startMinute
        self.durationMinutes = task.durationMinutes
        self.spaceId = task.spaceId
        self.checklist = task.checklist
        self.sourceNoteId = task.sourceNoteId
    }

    var canDelete: Bool { isPersisted }

    /// Vrai quand une tâche neuve a un titre : « Ajouter » est possible, et la fermer d'un geste demanderait confirmation.
    var canAdd: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// « Ajouter » : la tâche neuve est enregistrée, puis l'écran se ferme.
    func add() async {
        defersSaving = false
        await finish()
    }

    /// « Annuler » : la tâche neuve n'est pas enregistrée.
    func discard() {
        isDiscarded = true
        saveTask?.cancel()
    }

    /// La tâche telle que la base la garde, `nil` tant qu'elle n'y est pas (titre vide) ou si elle a été supprimée.
    var savedTask: TaskItem? {
        isPersisted && !isDeleted && !task.title.isEmpty ? task : nil
    }

    /// Ajoute un élément à la fin de la liste. Un texte vide n'ajoute rien.
    func addChecklistItem(_ title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        checklist.append(ChecklistItem(title: trimmed))
    }

    func setChecklistItem(_ id: UUID, done: Bool) {
        guard let index = checklist.firstIndex(where: { $0.id == id }) else { return }
        checklist[index].isDone = done
    }

    /// Déplace des éléments à la position `destination`, comme `onMove` l'attend (D107).
    func moveChecklistItems(from source: IndexSet, to destination: Int) {
        checklist.move(fromOffsets: source, toOffset: destination)
    }

    /// Un élément lâché à la position `destination` de la liste. Ce qui n'en vient pas est ignoré.
    func dropChecklistItem(_ id: UUID, at destination: Int) {
        guard let index = checklist.firstIndex(where: { $0.id == id }) else { return }
        moveChecklistItems(from: IndexSet(integer: index), to: destination)
    }

    func removeChecklistItem(_ id: UUID) {
        checklist.removeAll { $0.id == id }
    }

    func setDueEnabled(_ enabled: Bool) {
        dueDate = enabled ? Calendar.current.startOfDay(for: .now) : nil
    }

    /// Active ou coupe le rappel. La permission est demandée au premier rappel, jamais avant.
    func setReminderEnabled(_ enabled: Bool) async {
        guard enabled else {
            // Couper « Rappel » coupe tous les rappels de la tâche, pas seulement le premier.
            reminderDate = nil
            extraReminders = []
            return
        }
        guard await services.reminders.requestPermission() else {
            showsPermissionAlert = true
            return
        }
        reminderDate = Self.defaultReminderDate(dueDate: dueDate)
    }

    // MARK: - Plusieurs rappels (D128)

    /// Le nombre de rappels posés, le premier compris.
    var reminderCount: Int {
        (reminderDate == nil ? 0 : 1) + extraReminders.count
    }

    /// Vrai si l'on peut encore ajouter un rappel : le premier doit exister, et il y en a cinq au plus.
    var canAddReminder: Bool {
        reminderDate != nil && reminderCount < TaskItem.maximumReminders
    }

    /// Vrai si ajouter un rappel demande Minglezy Plus : le gratuit s'arrête au premier.
    var addingReminderNeedsPlus: Bool {
        reminderCount >= TaskItem.freeReminders
    }

    /// Ajoute un rappel, une heure après le dernier. Sans effet s'il n'y a pas de premier rappel ou si la tâche en a déjà cinq.
    func addReminder(now: Date = .now) {
        guard canAddReminder, let last = ([reminderDate] + extraReminders).compactMap({ $0 }).max() else { return }
        extraReminders.append(max(last, now).addingTimeInterval(3_600))
    }

    func setExtraReminder(at index: Int, to date: Date) {
        guard extraReminders.indices.contains(index) else { return }
        extraReminders[index] = date
    }

    func removeExtraReminder(at index: Int) {
        guard extraReminders.indices.contains(index) else { return }
        extraReminders.remove(at: index)
    }

    // MARK: - Bloc de temps (D128)

    /// Donne une heure de début et une durée à la tâche, ou les retire. Sans échéance, rien ne se passe.
    func setTimeBlockEnabled(_ enabled: Bool) {
        if enabled {
            guard dueDate != nil else { return }
            startMinute = TaskItem.defaultStartMinute
            durationMinutes = TaskItem.defaultDurationMinutes
        } else {
            startMinute = nil
            durationMinutes = nil
        }
    }

    /// L'heure de début, ce jour-là.
    func startDate(calendar: Calendar = .current) -> Date? {
        guard let dueDate, let startMinute else { return nil }
        return calendar.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: dueDate)
    }

    func setStartTime(_ date: Date, calendar: Calendar = .current) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        startMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    /// Le moment d'un rappel « avant », si le début est connu et que ce moment n'est pas déjà passé.
    func reminderDate(before offset: ReminderOffset, now: Date = .now, calendar: Calendar = .current) -> Date? {
        guard let start = startDate(calendar: calendar) else { return nil }
        let date = offset.date(before: start)
        return date > now ? date : nil
    }

    /// Pose un rappel avant le début de la tâche. Il devient le premier rappel s'il n'y en a pas encore, sinon un rappel de plus.
    /// La permission est demandée au premier rappel, comme pour un rappel ordinaire.
    func addReminder(before offset: ReminderOffset) async {
        guard let date = reminderDate(before: offset) else { return }
        if reminderDate == nil {
            guard await services.reminders.requestPermission() else {
                showsPermissionAlert = true
                return
            }
            reminderDate = date
        } else if canAddReminder {
            extraReminders.append(date)
        }
    }

    /// 9 h le jour de l'échéance si elle est à venir, sinon dans une heure.
    static func defaultReminderDate(dueDate: Date?, now: Date = .now, calendar: Calendar = .current) -> Date {
        let morning = dueDate.flatMap { calendar.date(bySettingHour: 9, minute: 0, second: 0, of: $0) }
        if let morning, morning > now { return morning }
        let inOneHour = now.addingTimeInterval(3_600)
        return calendar.date(bySetting: .second, value: 0, of: inOneHour) ?? inOneHour
    }

    func markDirty() {
        guard !isAdopting else { return }
        isDirty = true
        // Une tâche neuve attend « Ajouter » pour être écrite.
        guard !defersSaving else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await self?.flush()
        }
    }

    /// Enregistre la tâche si elle a changé, après les enregistrements déjà demandés (voir `SaveQueue`).
    func flush() async {
        await saves.run { [weak self] in await self?.save() }
    }

    private func save() async {
        guard isDirty, !isDeleted, !isDiscarded, !defersSaving else { return }
        isDirty = false
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isPersisted || !trimmed.isEmpty else { return }
        task.title = trimmed
        task.details = details
        task.priority = priority
        task.dueAt = dueDate
        task.recurrence = recurrence
        task.recurrenceRule = recurrence.flatMap { recurrence in
            // « Le deuxième mardi » suit l'échéance si on l'a changée depuis (D145).
            var rule = recurrenceRule
            // Seulement si l'échéance a changé : sinon « le dernier vendredi » deviendrait « le quatrième » au premier
            // enregistrement (D147).
            if rule?.monthlyWeekday != nil, let dueDate, dueDate != known?.dueAt {
                rule?.monthlyWeekday = RecurrenceRule.MonthlyWeekday(of: dueDate, calendar: .current)
            }
            return rule?.normalized(for: recurrence)
        }
        task.reminderAt = reminderDate
        task.extraReminders = extraReminders
        task.startMinute = dueDate == nil ? nil : startMinute
        task.durationMinutes = dueDate == nil || startMinute == nil ? nil : durationMinutes
        task.spaceId = spaceId
        task.checklist = checklist
        task.sourceNoteId = sourceNoteId
        task.updatedAt = .now
        let sent = task
        do {
            // Si la synchronisation a modifié la tâche pendant l'édition, ce que l'écran n'a pas touché n'est pas défait.
            let saved = try await services.tasks.saveEdited(sent, basedOn: known)
            known = saved
            task = saved
            isPersisted = true
            adopt(saved, sent: sent)
        } catch is SharedStructureError {
            // Le dossier choisi refuse la tâche (dossier reçu d'une autre personne) : elle reste où elle était, et le reste de
            // ce qui a été écrit est enregistré au lieu d'échouer à chaque fois (D147).
            spaceId = known?.spaceId
            task.spaceId = known?.spaceId
            isDirty = true
        } catch {
            isDirty = true
        }
    }

    /// Affiche ce qui a changé ailleurs pendant l'édition, sans toucher à ce que l'utilisateur a modifié pendant l'écriture.
    private func adopt(_ saved: TaskItem, sent: TaskItem) {
        isAdopting = true
        defer { isAdopting = false }
        // Un champ que l'utilisateur n'a pas retouché pendant l'écriture prend la valeur que la base garde.
        func take<Value: Equatable>(_ field: KeyPath<TaskItem, Value>, current: Value, assign: (Value) -> Void) {
            if saved[keyPath: field] != sent[keyPath: field], current == sent[keyPath: field] { assign(saved[keyPath: field]) }
        }
        take(\.title, current: title.trimmingCharacters(in: .whitespacesAndNewlines)) { title = $0 }
        take(\.details, current: details) { details = $0 }
        take(\.priority, current: priority) { priority = $0 }
        take(\.dueAt, current: dueDate) { dueDate = $0 }
        take(\.recurrence, current: recurrence) { recurrence = $0 }
        take(\.recurrenceRule, current: recurrenceRule) { recurrenceRule = $0 }
        take(\.reminderAt, current: reminderDate) { reminderDate = $0 }
        take(\.extraReminders, current: extraReminders) { extraReminders = $0 }
        take(\.startMinute, current: startMinute) { startMinute = $0 }
        take(\.durationMinutes, current: durationMinutes) { durationMinutes = $0 }
        take(\.spaceId, current: spaceId) { spaceId = $0 }
        take(\.checklist, current: checklist) { checklist = $0 }
        take(\.sourceNoteId, current: sourceNoteId) { sourceNoteId = $0 }
    }

    /// À la sortie de l'écran : enregistre, et met à la corbeille une tâche restée sans titre.
    func finish() async {
        // Un élément dont on a effacé le texte n'est pas gardé.
        checklist.removeAll { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        saveTask?.cancel()
        await flush()
        if isPersisted, !isDeleted, task.title.isEmpty {
            try? await services.tasks.trash(id: task.id)
        }
    }

    func delete() async {
        saveTask?.cancel()
        isDeleted = true
        // Un enregistrement en cours se termine d'abord : la tâche qu'il vient de créer part aussi à la corbeille.
        await saves.drain()
        if isPersisted {
            try? await services.tasks.trash(id: task.id)
        }
    }
}
