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

    /// Insère la tâche ou met à jour celle qui porte le même identifiant.
    public func save(_ task: TaskItem) async throws {
        try await database.writer.write { db in
            try task.save(db)
        }
        await reminders.sync(task)
    }

    public func task(id: UUID) async throws -> TaskItem? {
        try await database.reader.read { db in
            try TaskItem.fetchOne(db, key: id)
        }
    }

    /// Termine la tâche, ou la rouvre. Une tâche terminée ne sonne plus.
    public func setDone(_ done: Bool, id: UUID, now: Date = .now) async throws {
        let updated = try await database.writer.write { db -> TaskItem? in
            guard var task = try TaskItem.fetchOne(db, key: id) else { return nil }
            task.status = done ? .done : .todo
            task.completedAt = done ? now : nil
            task.updatedAt = now
            try task.update(db)
            return task
        }
        if let updated { await reminders.sync(updated) }
    }

    /// Suppression logique : la tâche reste en base pour la corbeille et la synchronisation.
    public func trash(id: UUID, now: Date = .now) async throws {
        let updated = try await database.writer.write { db -> TaskItem? in
            guard var task = try TaskItem.fetchOne(db, key: id) else { return nil }
            task.deletedAt = now
            task.updatedAt = now
            try task.update(db)
            return task
        }
        if let updated { await reminders.sync(updated) }
    }

    /// Les tâches ouvertes et les plus récemment terminées. La liste se met à jour
    /// à chaque changement de la base.
    public func observeLists(doneLimit: Int = 30) -> AsyncValueObservation<TaskLists> {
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
                    .limit(doneLimit)
                    .fetchAll(db)
                return TaskLists(open: open, done: done)
            }
            .values(in: database.reader)
    }
}
