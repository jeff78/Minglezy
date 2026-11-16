import Foundation
import GRDB

/// Lecture et écriture des tâches. Chaque écriture met aussi à jour la notification du rappel.
public final class TaskRepository: Sendable {
    private let database: AppDatabase
    private let reminders: any ReminderScheduling

    public init(database: AppDatabase, reminders: any ReminderScheduling) {
        self.database = database
        self.reminders = reminders
    }

    /// Refuse d'écrire une tâche d'un dossier partagé en lecture seule (décision D113).
    static func requireEditable(_ id: UUID, spaceId: UUID?, in db: Database) throws {
        let info = try ShareResolver.info(forTask: id, in: db) ?? ShareResolver.info(forSpace: spaceId, in: db)
        try ShareResolver.requireEditable(info)
    }

    /// Les tâches qu'on peut mettre à la corbeille : celles qui sont à soi, ou d'un dossier partagé qu'on peut modifier.
    static func trashableIds(_ ids: [UUID], in db: Database) throws -> [UUID] {
        try ids.filter { try ShareResolver.removalOfTask(try ShareResolver.info(forTask: $0, in: db)) == .trash }
    }

    /// Ranger une tâche : dans un dossier partagé, le rangement est au propriétaire.
    static func requireMovable(_ id: UUID, to spaceId: UUID?, in db: Database) throws {
        try ShareResolver.requireMovable(
            current: try ShareResolver.info(forTask: id, in: db),
            into: try ShareResolver.info(forSpace: spaceId, in: db)
        )
    }

    /// Une tâche enregistrée avec un autre dossier que celui de la base est une tâche rangée ailleurs : mêmes règles que `move`.
    static func requireMovableIfChanged(_ task: TaskItem, in db: Database) throws {
        guard let current = try TaskItem.fetchOne(db, key: task.id), current.spaceId != task.spaceId else { return }
        try requireMovable(task.id, to: task.spaceId, in: db)
    }

    /// Insère la tâche ou met à jour celle qui porte le même identifiant.
    public func save(_ task: TaskItem) async throws {
        try await database.writer.write { db in
            try Self.requireEditable(task.id, spaceId: task.spaceId, in: db)
            try Self.requireMovableIfChanged(task, in: db)
            try task.save(db)
        }
        await reminders.sync(task)
    }

    /// Enregistre la tâche depuis son écran sans défaire ce qui a changé ailleurs pendant l'édition.
    ///
    /// `known` est la tâche telle que l'écran la connaît : relue de la base à l'ouverture ou à son dernier
    /// enregistrement, `nil` pour une tâche neuve. Si la base a changé depuis, par exemple après un échange avec iCloud,
    /// chaque champ que l'écran n'a pas modifié prend la valeur de la base : une tâche terminée sur un autre iPhone
    /// le reste. Un champ modifié des deux côtés garde la valeur de l'écran, la plus récente. Comme pour une note,
    /// la corbeille n'est pas reprise : une tâche qu'on est en train de modifier ici en ressort.
    /// Renvoie la tâche telle que la base la garde.
    public func saveEdited(_ task: TaskItem, basedOn known: TaskItem?) async throws -> TaskItem {
        let saved = try await database.writer.write { db -> TaskItem in
            try Self.requireEditable(task.id, spaceId: task.spaceId, in: db)
            try Self.requireMovableIfChanged(task, in: db)
            var merged = task
            if let known, let current = try TaskItem.fetchOne(db, key: task.id),
                current.updatedAt.databaseMilliseconds != known.updatedAt.databaseMilliseconds
            {
                merged = Self.merge(task, known: known, current: current)
            }
            try merged.save(db)
            return try TaskItem.fetchOne(db, key: merged.id) ?? merged
        }
        await reminders.sync(saved)
        return saved
    }

    /// La version de l'écran, où chaque champ resté tel que l'écran le connaissait suit la base.
    static func merge(_ edited: TaskItem, known: TaskItem, current: TaskItem) -> TaskItem {
        var merged = edited
        func follow<Value: Equatable>(_ field: WritableKeyPath<TaskItem, Value>) {
            if edited[keyPath: field] == known[keyPath: field] {
                merged[keyPath: field] = current[keyPath: field]
            }
        }
        follow(\.title)
        follow(\.details)
        follow(\.dueAt)
        follow(\.reminderAt)
        follow(\.priority)
        follow(\.spaceId)
        follow(\.sourceNoteId)
        follow(\.isFavorite)
        follow(\.recurrence)
        follow(\.recurrenceRule)
        follow(\.checklist)
        follow(\.sortOrder)
        follow(\.extraReminders)
        follow(\.startMinute)
        follow(\.durationMinutes)
        // Le statut et la date de fin vont ensemble.
        if edited.status == known.status {
            merged.status = current.status
            merged.completedAt = current.completedAt
        }
        return merged
    }

    public func task(id: UUID) async throws -> TaskItem? {
        try await database.reader.read { db in
            try TaskItem.fetchOne(db, key: id)
        }
    }

    /// Termine la tâche, ou la rouvre. Une tâche terminée ne sonne plus. Une tâche qui se répète n'est pas terminée :
    /// elle passe à sa prochaine échéance et son rappel avec elle (voir `TaskItem.rolledForward`). La fois qui vient d'être
    /// faite est gardée dans « Terminées » par une copie terminée (voir `TaskItem.finishedOccurrence`, D178).
    public func setDone(_ done: Bool, id: UUID, now: Date = .now, calendar: Calendar = .current) async throws {
        let updated = try await database.writer.write { db -> TaskItem? in
            guard var task = try TaskItem.fetchOne(db, key: id) else { return nil }
            try Self.requireEditable(id, spaceId: task.spaceId, in: db)
            if done, let rolled = task.rolledForward(now: now, calendar: calendar) {
                try task.finishedOccurrence(now: now).insert(db)
                task = rolled
            } else {
                task.status = done ? .done : .todo
                task.completedAt = done ? now : nil
                task.updatedAt = now
            }
            try task.update(db)
            return task
        }
        if let updated { await reminders.sync(updated) }
    }

    /// Reprogramme au lancement les rappels des tâches ouvertes : les 64 plus proches (D128). Les tâches terminées, supprimées ou sans
    /// rappel à venir n'y entrent pas. Ne fait rien tant que la permission n'a pas été demandée.
    public func refreshReminders(now: Date = .now) async {
        let tasks =
            (try? await database.reader.read { db in
                try TaskItem
                    .filter(
                        Column("deletedAt") == nil && Column("status") == TaskItem.Status.todo.rawValue
                            // Une tâche peut n'avoir que des rappels en plus (deux appareils qui se croisent, D128) : ils sonnent aussi (D147).
                            && (Column("reminderAt") != nil || (Column("extraReminders") != nil && Column("extraReminders") != "[]")))
                    .fetchAll(db)
            }) ?? []
        await reminders.refreshAll(tasks)
    }

    /// Enregistre la place d'une tâche que l'utilisateur vient de glisser (D101).
    ///
    /// `orderedIds` est la liste telle qu'elle s'affiche **après** le déplacement : toutes les tâches du groupe, dans l'ordre.
    /// `moved` est la tâche déplacée. Si ses voisins ont déjà une place, seule la tâche déplacée change : elle prend un nombre
    /// entre les leurs, donc une seule ligne est écrite et envoyée. Au premier déplacement, ou si l'espace entre deux
    /// places est devenu trop petit, tout le groupe reçoit des places neuves (0, 1, 2...), dans l'ordre affiché.
    public func reorder(orderedIds: [UUID], moved: UUID, now: Date = .now) async throws {
        guard let index = orderedIds.firstIndex(of: moved) else { return }
        try await database.writer.write { db in
            let tasks = try TaskItem.filter(keys: orderedIds).fetchAll(db)
            let byId = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            guard byId[moved] != nil else { return }
            let before = index > 0 ? byId[orderedIds[index - 1]]?.sortOrder : nil
            let after = index + 1 < orderedIds.count ? byId[orderedIds[index + 1]]?.sortOrder : nil
            let hasBefore = index > 0
            let hasAfter = index + 1 < orderedIds.count

            var order: Double?
            switch (hasBefore, hasAfter) {
            case (false, false): order = 0
            case (false, true): order = after.map { $0 - 1 }
            case (true, false): order = before.map { $0 + 1 }
            case (true, true):
                if let before, let after, after - before > Self.smallestGap { order = (before + after) / 2 }
            }

            if let order {
                _ = try TaskItem.filter(key: moved).updateAll(db, Column("sortOrder").set(to: order), Column("updatedAt").set(to: now))
            } else {
                // Un voisin n'a pas de place, ou l'espace est trop petit : tout le groupe est renuméroté.
                for (position, id) in orderedIds.enumerated() where byId[id]?.sortOrder != Double(position) {
                    _ = try TaskItem.filter(key: id).updateAll(
                        db, Column("sortOrder").set(to: Double(position)), Column("updatedAt").set(to: now))
                }
            }
        }
    }

    /// Passe la tâche à un autre jour, quand on la dépose sur un jour du calendrier (D102). L'échéance devient le début de ce
    /// jour. Le rappel avance ou recule du même nombre de jours, à la même heure, et la notification est reprogrammée. La tâche
    /// perd la place qu'on lui avait donnée : elle prend sa place dans le nouveau jour comme une tâche qui y arrive. Déposer sur
    /// le jour où elle est déjà ne change rien. Une tâche terminée ou à la corbeille n'est pas déplacée.
    public func reschedule(id: UUID, to day: Date, now: Date = .now, calendar: Calendar = .current) async throws {
        let updated = try await database.writer.write { db -> TaskItem? in
            guard var task = try TaskItem.fetchOne(db, key: id), task.deletedAt == nil, task.status == .todo else { return nil }
            let target = calendar.startOfDay(for: day)
            if let due = task.dueAt, calendar.startOfDay(for: due) == target { return nil }
            if let due = task.dueAt {
                let shift = calendar.dateComponents([.day], from: calendar.startOfDay(for: due), to: target).day ?? 0
                func moved(_ reminder: Date) -> Date { calendar.date(byAdding: .day, value: shift, to: reminder) ?? reminder }
                task.reminderAt = task.reminderAt.map(moved)
                task.extraReminders = task.extraReminders.map(moved)
            }
            task.dueAt = target
            task.sortOrder = nil
            task.updatedAt = now
            try task.update(db)
            return task
        }
        if let updated { await reminders.sync(updated) }
    }

    /// En dessous de cet écart entre deux places, on renumérote le groupe plutôt que de couper encore en deux.
    private static let smallestGap = 1e-9

    /// Suppression logique : la tâche reste en base pour la corbeille et la synchronisation.
    public func trash(id: UUID, now: Date = .now) async throws {
        let updated = try await database.writer.write { db -> TaskItem? in
            guard try Self.trashableIds([id], in: db) == [id], var task = try TaskItem.fetchOne(db, key: id) else { return nil }
            task.deletedAt = now
            task.updatedAt = now
            try task.update(db)
            return task
        }
        if let updated { await reminders.sync(updated) }
    }

    /// Plusieurs tâches à la fois, pour la sélection dans une liste (D110). Chacune ne sonne plus.
    public func trash(ids: [UUID], now: Date = .now) async throws {
        let trashed = try await database.writer.write { db -> [TaskItem] in
            var trashed: [TaskItem] = []
            for id in try Self.trashableIds(ids, in: db) {
                guard var task = try TaskItem.fetchOne(db, key: id), task.deletedAt == nil else { continue }
                task.deletedAt = now
                task.updatedAt = now
                try task.update(db)
                trashed.append(task)
            }
            return trashed
        }
        for task in trashed { await reminders.sync(task) }
    }

    /// Range la tâche dans un espace, ou la sort de son espace quand `spaceId` est `nil`.
    public func move(id: UUID, to spaceId: UUID?, now: Date = .now) async throws {
        try await database.writer.write { db in
            try Self.requireMovable(id, to: spaceId, in: db)
            _ =
                try TaskItem
                .filter(key: id)
                .updateAll(db, Column("spaceId").set(to: spaceId), Column("updatedAt").set(to: now))
        }
    }

    public func setFavorite(_ isFavorite: Bool, id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try TaskItem
                .filter(key: id)
                .updateAll(db, Column("isFavorite").set(to: isFavorite), Column("updatedAt").set(to: now))
        }
    }

    /// Les tâches en favori, ouvertes ou terminées.
    public func observeFavorites() -> AsyncValueObservation<[TaskItem]> {
        ValueObservation
            .tracking { db in
                try TaskItem
                    .filter(Column("deletedAt") == nil && Column("isFavorite") == true)
                    .order(Column("updatedAt").desc)
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }

    /// Les tâches vivantes qui viennent de cette note, ouvertes ou terminées. Elles servent à la note, qui affiche leur
    /// nombre et l'état de ses cases liées (D58), et se mettent à jour à chaque changement de la base.
    public func observeTasks(ofNote noteId: UUID) -> AsyncValueObservation<[TaskItem]> {
        ValueObservation
            .tracking { db in
                try TaskItem
                    .filter(Column("deletedAt") == nil && Column("sourceNoteId") == noteId)
                    .order(Column("createdAt"))
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }

    /// Les tâches, ouvertes ou terminées, dont l'échéance tombe dans `[start, end[`. Sert au calendrier, qui montre
    /// aussi ce qui est fait, et les tâches ouvertes qui se répètent depuis plus tôt, dont les prochaines fois peuvent tomber dans
    /// la période (D109). La liste se met à jour à chaque changement de la base.
    public func observeScheduled(from start: Date, to end: Date) -> AsyncValueObservation<[TaskItem]> {
        ValueObservation
            .tracking { db in
                try TaskItem
                    .filter(
                        Column("deletedAt") == nil
                            && ((Column("dueAt") >= start && Column("dueAt") < end)
                                // Une tâche qui se répète et dont l'échéance précède la période revient peut-être dedans (D109).
                                || (Column("recurrence") != nil && Column("status") == TaskItem.Status.todo.rawValue
                                    && Column("dueAt") < start)))
                    .fetchAll(db)
            }
            .values(in: database.reader)
    }

    /// Les tâches ouvertes, puis toutes les terminées, la plus récemment terminée d'abord : une tâche terminée reste
    /// accessible tant qu'elle n'est pas supprimée (D100). La liste se met à jour à chaque changement de la base.
    public func observeLists() -> AsyncValueObservation<TaskLists> {
        ValueObservation
            .tracking { db in
                let alive = TaskItem.filter(Column("deletedAt") == nil)
                let open =
                    try alive
                    .filter(Column("status") == TaskItem.Status.todo.rawValue)
                    .fetchAll(db)
                let done =
                    try alive
                    .filter(Column("status") == TaskItem.Status.done.rawValue)
                    .order(Column("completedAt").desc)
                    .fetchAll(db)
                return TaskLists(open: open, done: done)
            }
            .values(in: database.reader)
    }
}
