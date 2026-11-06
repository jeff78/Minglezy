import Foundation
import GRDB

/// Ce que la corbeille contient : les éléments supprimés depuis moins de 30 jours.
public struct TrashContents: Sendable, Equatable {
    public var notes: [Note]
    public var tasks: [TaskItem]
    public var spaces: [Space]

    public init(notes: [Note] = [], tasks: [TaskItem] = [], spaces: [Space] = []) {
        self.notes = notes
        self.tasks = tasks
        self.spaces = spaces
    }

    public var isEmpty: Bool {
        notes.isEmpty && tasks.isEmpty && spaces.isEmpty
    }
}

/// Corbeille : lecture, restauration et purge des éléments supprimés depuis plus de 30 jours.
public final class TrashRepository: Sendable {
    /// Durée pendant laquelle un élément supprimé reste récupérable.
    public static let retentionDays = 30

    private let database: AppDatabase
    private let attachments: AttachmentStore
    private let reminders: any ReminderScheduling

    public init(database: AppDatabase, attachments: AttachmentStore, reminders: any ReminderScheduling) {
        self.database = database
        self.attachments = attachments
        self.reminders = reminders
    }

    /// Le jour à partir duquel un élément supprimé n'est plus récupérable.
    public static func cutoff(now: Date = .now, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: -retentionDays, to: now) ?? now
    }

    /// Les éléments supprimés, du plus récent au plus ancien. Les notes restées vides n'y figurent pas.
    public func observe(now: Date = .now) -> AsyncValueObservation<TrashContents> {
        let cutoff = Self.cutoff(now: now)
        return
            ValueObservation
            .tracking { db in
                let notes =
                    try Note
                    .filter(Column("deletedAt") != nil && Column("deletedAt") >= cutoff)
                    .filter(Column("title") != "" || Column("blocks") != "[]")
                    .order(Column("deletedAt").desc)
                    .fetchAll(db)
                let tasks =
                    try TaskItem
                    .filter(Column("deletedAt") != nil && Column("deletedAt") >= cutoff)
                    .order(Column("deletedAt").desc)
                    .fetchAll(db)
                let spaces =
                    try Space
                    .filter(Column("deletedAt") != nil && Column("deletedAt") >= cutoff)
                    .order(Column("deletedAt").desc)
                    .fetchAll(db)
                return TrashContents(notes: notes, tasks: tasks, spaces: spaces)
            }
            .values(in: database.reader)
    }

    public func restoreNote(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Note
                .filter(key: id)
                .updateAll(db, Column("deletedAt").set(to: nil), Column("updatedAt").set(to: now))
        }
    }

    /// Restaure la tâche et reprogramme son rappel s'il est encore à venir.
    public func restoreTask(id: UUID, now: Date = .now) async throws {
        let restored = try await database.writer.write { db -> TaskItem? in
            guard var task = try TaskItem.fetchOne(db, key: id) else { return nil }
            task.deletedAt = nil
            task.updatedAt = now
            try task.update(db)
            return task
        }
        if let restored { await reminders.sync(restored) }
    }

    public func restoreSpace(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Space
                .filter(key: id)
                .updateAll(db, Column("deletedAt").set(to: nil), Column("updatedAt").set(to: now))
        }
    }

    /// Supprime pour de bon des notes déjà à la corbeille, images comprises. Une note qui n'y est pas est laissée telle quelle.
    /// Renvoie le nombre de notes supprimées.
    @discardableResult
    public func deleteNotesPermanently(ids: [UUID]) async throws -> Int {
        let (count, imageIds) = try await database.writer.write { db -> (Int, [UUID]) in
            let trashed = try Note.filter(keys: ids).filter(Column("deletedAt") != nil).fetchAll(db).map(\.id)
            let images = try Attachment.filter(trashed.contains(Column("noteId"))).fetchAll(db).map(\.id)
            _ = try Attachment.filter(trashed.contains(Column("noteId"))).deleteAll(db)
            return (try Note.filter(keys: trashed).deleteAll(db), images)
        }
        for id in imageIds { attachments.remove(id: id) }
        return count
    }

    /// Supprime pour de bon tout ce qui est à la corbeille : notes, tâches et dossiers.
    @discardableResult
    public func emptyAll() async throws -> Int {
        let (count, imageIds) = try await database.writer.write { db -> (Int, [UUID]) in
            let trashed = Column("deletedAt") != nil
            let noteIds = try Note.filter(trashed).fetchAll(db).map(\.id)
            let spaceIds = try Space.filter(trashed).fetchAll(db).map(\.id)
            let images = try Attachment.filter(noteIds.contains(Column("noteId"))).fetchAll(db).map(\.id)
            _ = try Attachment.filter(noteIds.contains(Column("noteId"))).deleteAll(db)
            _ = try Note.filter(spaceIds.contains(Column("spaceId"))).updateAll(db, Column("spaceId").set(to: nil))
            _ = try TaskItem.filter(spaceIds.contains(Column("spaceId"))).updateAll(db, Column("spaceId").set(to: nil))
            _ = try Space.filter(spaceIds.contains(Column("parentId"))).updateAll(db, Column("parentId").set(to: nil))
            let notes = try Note.filter(trashed).deleteAll(db)
            let tasks = try TaskItem.filter(trashed).deleteAll(db)
            let spaces = try Space.filter(trashed).deleteAll(db)
            return (notes + tasks + spaces, images)
        }
        for id in imageIds { attachments.remove(id: id) }
        return count
    }

    /// Supprime pour de bon ce qui est à la corbeille depuis plus de 30 jours, images comprises.
    /// Renvoie le nombre d'éléments supprimés.
    @discardableResult
    public func purgeExpired(now: Date = .now) async throws -> Int {
        let cutoff = Self.cutoff(now: now)
        let (count, imageIds) = try await database.writer.write { db -> (Int, [UUID]) in
            let expired = Column("deletedAt") != nil && Column("deletedAt") < cutoff
            let noteIds = try Note.filter(expired).fetchAll(db).map(\.id)
            let spaceIds = try Space.filter(expired).fetchAll(db).map(\.id)

            let images = try Attachment.filter(noteIds.contains(Column("noteId"))).fetchAll(db).map(\.id)
            _ = try Attachment.filter(noteIds.contains(Column("noteId"))).deleteAll(db)

            // Ce qui était rangé dans un espace purgé n'a plus d'espace.
            _ = try Note.filter(spaceIds.contains(Column("spaceId"))).updateAll(db, Column("spaceId").set(to: nil))
            _ = try TaskItem.filter(spaceIds.contains(Column("spaceId"))).updateAll(db, Column("spaceId").set(to: nil))
            _ = try Space.filter(spaceIds.contains(Column("parentId"))).updateAll(db, Column("parentId").set(to: nil))

            let notes = try Note.filter(expired).deleteAll(db)
            let tasks = try TaskItem.filter(expired).deleteAll(db)
            let spaces = try Space.filter(expired).deleteAll(db)
            let smartFolders = try SmartFolder.filter(expired).deleteAll(db)
            return (notes + tasks + spaces + smartFolders, images)
        }
        for id in imageIds {
            attachments.remove(id: id)
        }
        return count
    }
}
