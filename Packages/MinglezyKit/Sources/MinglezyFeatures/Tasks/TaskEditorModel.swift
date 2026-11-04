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
    var dueDate: Date? { didSet { if dueDate != oldValue { markDirty() } } }
    var reminderDate: Date? { didSet { if reminderDate != oldValue { markDirty() } } }
    var isFavorite: Bool { didSet { if isFavorite != oldValue { markDirty() } } }
    /// L'espace où la tâche est rangée.
    var spaceId: UUID? { didSet { if spaceId != oldValue { markDirty() } } }
    /// Vrai quand l'utilisateur veut un rappel mais que les notifications sont refusées.
    var showsPermissionAlert = false

    let sourceNoteId: UUID?

    @ObservationIgnored private var task: TaskItem
    @ObservationIgnored private var isPersisted: Bool
    @ObservationIgnored private var isDirty = false
    @ObservationIgnored private var isDeleted = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let saves = SaveQueue()
    @ObservationIgnored private let services: AppServices

    init(task: TaskItem, services: AppServices, isNew: Bool) {
        self.task = task
        self.services = services
        self.isPersisted = !isNew
        // Une tâche neuve déjà remplie, par exemple depuis une note, doit être enregistrée même si on n'y touche pas.
        self.isDirty = isNew && !task.title.isEmpty
        self.title = task.title
        self.details = task.details
        self.priority = task.priority
        self.dueDate = task.dueAt
        self.reminderDate = task.reminderAt
        self.isFavorite = task.isFavorite
        self.spaceId = task.spaceId
        self.sourceNoteId = task.sourceNoteId
    }

    var canDelete: Bool { isPersisted }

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
        task.reminderAt = reminderDate
        task.isFavorite = isFavorite
        task.spaceId = spaceId
        task.updatedAt = .now
        do {
            try await services.tasks.save(task)
            isPersisted = true
        } catch {
            isDirty = true
        }
    }

    /// Transforme la tâche en projet qui la contient. Renvoie le projet, ou `nil` si la tâche n'est pas encore enregistrée.
    func makeProject() async -> Space? {
        saveTask?.cancel()
        isDirty = true
        await flush()
        guard isPersisted, !isDeleted, !task.title.isEmpty else { return nil }
        guard let project = try? await services.spaces.makeProject(fromTask: task.id) else { return nil }
        // Le projet a déjà été écrit en base : on suit sans remettre l'écran en attente d'enregistrement.
        task.spaceId = project.id
        spaceId = project.id
        isDirty = false
        return project
    }

    /// À la sortie de l'écran : enregistre, et met à la corbeille une tâche restée sans titre.
    func finish() async {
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
