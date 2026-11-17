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

/// Des éléments choisis dans la corbeille, pour les restaurer ou les supprimer pour de bon en une seule opération.
public struct TrashSelection: Sendable, Equatable {
    public var noteIds: Set<UUID>
    public var taskIds: Set<UUID>
    public var spaceIds: Set<UUID>

    public init(noteIds: Set<UUID> = [], taskIds: Set<UUID> = [], spaceIds: Set<UUID> = []) {
        self.noteIds = noteIds
        self.taskIds = taskIds
        self.spaceIds = spaceIds
    }

    public var count: Int {
        noteIds.count + taskIds.count + spaceIds.count
    }

    public var isEmpty: Bool {
        noteIds.isEmpty && taskIds.isEmpty && spaceIds.isEmpty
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
    /// La limite suit la même heure que la purge (voir `ServerClock`) : une horloge en avance ne cache rien de ce qui reste.
    public func observe(now: Date = .now) -> AsyncValueObservation<TrashContents> {
        // Lue une fois : `syncMeta` change à chaque échange avec iCloud, la liste n'a pas à se relire pour autant.
        let reference = (try? database.reader.read { db in try ServerClock.reference(now: now, in: db) }) ?? now
        let cutoff = Self.cutoff(now: reference)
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

    /// Restaure d'un coup les éléments choisis. Un élément qui n'est pas à la corbeille est laissé tel quel. Les tâches
    /// restaurées reprogramment leur rappel s'il est encore à venir.
    public func restore(_ selection: TrashSelection, now: Date = .now) async throws {
        let restoredTasks = try await database.writer.write { db -> [TaskItem] in
            let trashed = Column("deletedAt") != nil
            let restored = [Column("deletedAt").set(to: nil), Column("updatedAt").set(to: now)]
            _ = try Note.filter(keys: selection.noteIds).filter(trashed).updateAll(db, restored)
            _ = try Space.filter(keys: selection.spaceIds).filter(trashed).updateAll(db, restored)
            var tasks: [TaskItem] = []
            for var task in try TaskItem.filter(keys: selection.taskIds).filter(trashed).fetchAll(db) {
                task.deletedAt = nil
                task.updatedAt = now
                try task.update(db)
                tasks.append(task)
            }
            return tasks
        }
        for task in restoredTasks { await reminders.sync(task) }
    }

    /// Supprime pour de bon des notes déjà à la corbeille, images comprises. Une note qui n'y est pas est laissée telle quelle.
    /// Renvoie le nombre de notes supprimées.
    @discardableResult
    public func deleteNotesPermanently(ids: [UUID]) async throws -> Int {
        try await deletePermanently(TrashSelection(noteIds: Set(ids)))
    }

    /// Supprime pour de bon les éléments choisis, qui doivent déjà être à la corbeille : un élément qui n'y est pas est laissé
    /// tel quel. Les images des notes partent avec elles. Ce qui était rangé dans un dossier supprimé n'a plus de dossier.
    /// La suppression est envoyée aux autres appareils comme toute autre. Renvoie le nombre d'éléments supprimés.
    @discardableResult
    public func deletePermanently(_ selection: TrashSelection) async throws -> Int {
        let (count, imageIds) = try await database.writer.write { db -> (Int, [UUID]) in
            let trashed = Column("deletedAt") != nil
            return try Self.erase(
                db,
                noteIds: try Note.filter(keys: selection.noteIds).filter(trashed).fetchAll(db).map(\.id),
                taskIds: try TaskItem.filter(keys: selection.taskIds).filter(trashed).fetchAll(db).map(\.id),
                spaceIds: try Space.filter(keys: selection.spaceIds).filter(trashed).fetchAll(db).map(\.id)
            )
        }
        for id in imageIds { attachments.remove(id: id) }
        await eraseJournal(after: count)
        return count
    }

    /// Supprime pour de bon tout ce qui est à la corbeille : notes, tâches et dossiers.
    @discardableResult
    public func emptyAll() async throws -> Int {
        let (count, imageIds) = try await database.writer.write { db -> (Int, [UUID]) in
            let trashed = Column("deletedAt") != nil
            return try Self.erase(
                db,
                noteIds: try Note.filter(trashed).fetchAll(db).map(\.id),
                taskIds: try TaskItem.filter(trashed).fetchAll(db).map(\.id),
                spaceIds: try Space.filter(trashed).fetchAll(db).map(\.id)
            )
        }
        for id in imageIds { attachments.remove(id: id) }
        await eraseJournal(after: count)
        return count
    }

    /// Ce qui vient d'être effacé pour de bon ne reste pas lisible dans le journal de la base (D180).
    private func eraseJournal(after count: Int) async {
        if count > 0 { await database.eraseJournal() }
    }

    /// Efface ces lignes de la base. Les identifiants des images sont rendus pour que l'appelant efface aussi leurs fichiers,
    /// une fois l'écriture terminée.
    private static func erase(
        _ db: Database,
        noteIds: [UUID],
        taskIds: [UUID],
        spaceIds: [UUID]
    ) throws -> (count: Int, imageIds: [UUID]) {
        let images = try Attachment.filter(noteIds.contains(Column("noteId"))).fetchAll(db).map(\.id)
        _ = try Attachment.filter(noteIds.contains(Column("noteId"))).deleteAll(db)

        // Ce qui était rangé dans un espace effacé n'a plus d'espace.
        _ = try Note.filter(spaceIds.contains(Column("spaceId"))).updateAll(db, Column("spaceId").set(to: nil))
        _ = try TaskItem.filter(spaceIds.contains(Column("spaceId"))).updateAll(db, Column("spaceId").set(to: nil))
        _ = try Space.filter(spaceIds.contains(Column("parentId"))).updateAll(db, Column("parentId").set(to: nil))

        let notes = try Note.filter(keys: noteIds).deleteAll(db)
        let tasks = try TaskItem.filter(keys: taskIds).deleteAll(db)
        let spaces = try Space.filter(keys: spaceIds).deleteAll(db)
        return (notes + tasks + spaces, images)
    }

    /// Supprime pour de bon ce qui est à la corbeille depuis plus de 30 jours, images comprises.
    /// Avec la synchronisation, les 30 jours se comptent sans dépasser d'un jour l'heure du serveur iCloud (`ServerClock`, D180) :
    /// une horloge d'iPhone en avance n'efface plus ce qui vient d'être supprimé, ici et sur les autres appareils.
    /// Renvoie le nombre d'éléments supprimés.
    @discardableResult
    public func purgeExpired(now: Date = .now) async throws -> Int {
        let (count, imageIds) = try await database.writer.write { db -> (Int, [UUID]) in
            let cutoff = Self.cutoff(now: try ServerClock.reference(now: now, in: db))
            let expired = Column("deletedAt") != nil && Column("deletedAt") < cutoff
            let erased = try Self.erase(
                db,
                noteIds: try Note.filter(expired).fetchAll(db).map(\.id),
                taskIds: try TaskItem.filter(expired).fetchAll(db).map(\.id),
                spaceIds: try Space.filter(expired).fetchAll(db).map(\.id)
            )
            let smartFolders = try SmartFolder.filter(expired).deleteAll(db)
            let smartTaskLists = try SmartTaskList.filter(expired).deleteAll(db)
            return (erased.count + smartFolders + smartTaskLists, erased.imageIds)
        }
        for id in imageIds {
            attachments.remove(id: id)
        }
        await eraseJournal(after: count)
        return count
    }
}
