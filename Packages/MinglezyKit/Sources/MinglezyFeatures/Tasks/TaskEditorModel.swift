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
            if dueDate == nil { recurrence = nil }
            markDirty()
        }
    }
    var recurrence: Recurrence? { didSet { if recurrence != oldValue { markDirty() } } }
    var reminderDate: Date? { didSet { if reminderDate != oldValue { markDirty() } } }
    var isFavorite: Bool { didSet { if isFavorite != oldValue { markDirty() } } }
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
        // Une tâche neuve déjà remplie, par exemple depuis une note, doit être enregistrée même si on n'y touche pas.
        self.isDirty = isNew && !task.title.isEmpty
        self.title = task.title
        self.details = task.details
        self.priority = task.priority
        self.dueDate = task.dueAt
        self.recurrence = task.recurrence
        self.reminderDate = task.reminderAt
        self.isFavorite = task.isFavorite
        self.spaceId = task.spaceId
        self.checklist = task.checklist
        self.sourceNoteId = task.sourceNoteId
    }

    var canDelete: Bool { isPersisted }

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
            reminderDate = nil
            return
        }
        guard await services.reminders.requestPermission() else {
            showsPermissionAlert = true
            return
        }
        reminderDate = Self.defaultReminderDate(dueDate: dueDate)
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
        guard isDirty, !isDeleted else { return }
        isDirty = false
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isPersisted || !trimmed.isEmpty else { return }
        task.title = trimmed
        task.details = details
        task.priority = priority
        task.dueAt = dueDate
        task.recurrence = recurrence
        task.reminderAt = reminderDate
        task.isFavorite = isFavorite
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
        } catch {
            isDirty = true
        }
    }

    /// Affiche ce qui a changé ailleurs pendant l'édition, sans toucher à ce que l'utilisateur a modifié pendant l'écriture.
    private func adopt(_ saved: TaskItem, sent: TaskItem) {
        isAdopting = true
        defer { isAdopting = false }
        if saved.title != sent.title, title.trimmingCharacters(in: .whitespacesAndNewlines) == sent.title { title = saved.title }
        if saved.details != sent.details, details == sent.details { details = saved.details }
        if saved.priority != sent.priority, priority == sent.priority { priority = saved.priority }
        if saved.dueAt != sent.dueAt, dueDate == sent.dueAt { dueDate = saved.dueAt }
        if saved.recurrence != sent.recurrence, recurrence == sent.recurrence { recurrence = saved.recurrence }
        if saved.reminderAt != sent.reminderAt, reminderDate == sent.reminderAt { reminderDate = saved.reminderAt }
        if saved.isFavorite != sent.isFavorite, isFavorite == sent.isFavorite { isFavorite = saved.isFavorite }
        if saved.spaceId != sent.spaceId, spaceId == sent.spaceId { spaceId = saved.spaceId }
        if saved.checklist != sent.checklist, checklist == sent.checklist { checklist = saved.checklist }
        if saved.sourceNoteId != sent.sourceNoteId, sourceNoteId == sent.sourceNoteId { sourceNoteId = saved.sourceNoteId }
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
