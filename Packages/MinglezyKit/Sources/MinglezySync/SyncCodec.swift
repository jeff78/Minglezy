import Foundation
import MinglezyCore

/// Passage entre les modèles de l'app et les champs qui voyagent vers iCloud.
///
/// Un champ vide (`nil`) n'est pas écrit : son absence veut dire « rien ».
/// Le texte brut d'une note et le nom du fichier d'une image se déduisent du reste, donc ne voyagent pas.
enum SyncCodec {
    // MARK: - Note

    static func fields(of note: Note) -> SyncFields {
        var fields = SyncFields()
        fields["title"] = .text(note.title)
        fields["blocks"] = .text(note.blocks)
        fields["spaceId"] = note.spaceId.map(SyncValue.id)
        fields["isFavorite"] = .flag(note.isFavorite)
        addDates(&fields, created: note.createdAt, updated: note.updatedAt, deleted: note.deletedAt)
        return fields
    }

    static func note(id: UUID, fields: SyncFields) -> Note {
        var note = Note(id: id)
        note.title = fields.text("title") ?? ""
        note.blocks = fields.text("blocks") ?? "[]"
        note.plainText = NoteContent.plainText(of: NoteContent.decode(note.blocks))
        note.spaceId = fields.uuid("spaceId")
        note.isFavorite = fields.flag("isFavorite") ?? false
        readDates(fields, created: &note.createdAt, updated: &note.updatedAt, deleted: &note.deletedAt)
        return note
    }

    // MARK: - Tâche

    static func fields(of task: TaskItem) -> SyncFields {
        var fields = SyncFields()
        fields["title"] = .text(task.title)
        fields["details"] = .text(task.details)
        fields["dueAt"] = task.dueAt.map { .date($0) }
        fields["reminderAt"] = task.reminderAt.map { .date($0) }
        fields["priority"] = .integer(Int64(task.priority.rawValue))
        fields["status"] = .text(task.status.rawValue)
        fields["completedAt"] = task.completedAt.map { .date($0) }
        fields["spaceId"] = task.spaceId.map(SyncValue.id)
        fields["sourceNoteId"] = task.sourceNoteId.map(SyncValue.id)
        fields["isFavorite"] = .flag(task.isFavorite)
        fields["recurrence"] = task.recurrence.map { .text($0.rawValue) }
        fields["recurrenceRule"] = RecurrenceRule.syncText(task.recurrenceRule).map { .text($0) }
        fields["checklist"] = task.checklist.syncText.map { .text($0) }
        fields["sortOrder"] = task.sortOrder.map { .real($0) }
        fields["extraReminders"] = task.extraReminders.syncText.map { .text($0) }
        fields["startMinute"] = task.startMinute.map { .integer(Int64($0)) }
        fields["durationMinutes"] = task.durationMinutes.map { .integer(Int64($0)) }
        addDates(&fields, created: task.createdAt, updated: task.updatedAt, deleted: task.deletedAt)
        return fields
    }

    static func task(id: UUID, fields: SyncFields) -> TaskItem {
        var task = TaskItem(id: id)
        task.title = fields.text("title") ?? ""
        task.details = fields.text("details") ?? ""
        task.dueAt = fields.date("dueAt")
        task.reminderAt = fields.date("reminderAt")
        task.priority = fields.integer("priority").flatMap(TaskItem.Priority.init(rawValue:)) ?? .unset
        task.status = fields.text("status").flatMap(TaskItem.Status.init(rawValue:)) ?? .todo
        task.completedAt = fields.date("completedAt")
        task.spaceId = fields.uuid("spaceId")
        task.sourceNoteId = fields.uuid("sourceNoteId")
        task.isFavorite = fields.flag("isFavorite") ?? false
        // Un rythme inconnu, venu d'une version plus récente de l'app, est lu comme « ne se répète pas ».
        task.recurrence = fields.text("recurrence").flatMap(Recurrence.init(rawValue:))
        // Une règle sans rythme simple n'a pas de sens : elle est ignorée.
        task.recurrenceRule = task.recurrence == nil ? nil : RecurrenceRule(syncText: fields.text("recurrenceRule"))
        task.checklist = [ChecklistItem](syncText: fields.text("checklist"))
        task.sortOrder = fields.real("sortOrder")
        task.extraReminders = [Date](syncText: fields.text("extraReminders"))
        task.startMinute = fields.integer("startMinute").map { Int($0) }
        task.durationMinutes = fields.integer("durationMinutes").map { Int($0) }
        readDates(fields, created: &task.createdAt, updated: &task.updatedAt, deleted: &task.deletedAt)
        return task
    }

    // MARK: - Espace

    static func fields(of space: Space) -> SyncFields {
        var fields = SyncFields()
        fields["name"] = .text(space.name)
        fields["parentId"] = space.parentId.map(SyncValue.id)
        fields["sortOrder"] = .real(space.sortOrder)
        fields["color"] = space.color.map(SyncValue.text)
        fields["isPinned"] = .flag(space.isPinned)
        addDates(&fields, created: space.createdAt, updated: space.updatedAt, deleted: space.deletedAt)
        return fields
    }

    static func space(id: UUID, fields: SyncFields) -> Space {
        var space = Space(id: id, name: "")
        space.name = fields.text("name") ?? ""
        space.parentId = fields.uuid("parentId")
        space.sortOrder = fields.real("sortOrder") ?? 0
        space.color = fields.text("color")
        space.isPinned = fields.flag("isPinned") ?? false
        readDates(fields, created: &space.createdAt, updated: &space.updatedAt, deleted: &space.deletedAt)
        return space
    }

    // MARK: - Dossier intelligent

    static func fields(of folder: SmartFolder) -> SyncFields {
        var fields = SyncFields()
        fields["name"] = .text(folder.name)
        fields["rules"] = .text(folder.rules)
        fields["sortOrder"] = .real(folder.sortOrder)
        addDates(&fields, created: folder.createdAt, updated: folder.updatedAt, deleted: folder.deletedAt)
        return fields
    }

    static func smartFolder(id: UUID, fields: SyncFields) -> SmartFolder {
        var folder = SmartFolder(id: id, name: "")
        folder.name = fields.text("name") ?? ""
        folder.rules = fields.text("rules") ?? "{}"
        folder.sortOrder = fields.real("sortOrder") ?? 0
        readDates(fields, created: &folder.createdAt, updated: &folder.updatedAt, deleted: &folder.deletedAt)
        return folder
    }

    // MARK: - Listes intelligentes de tâches

    static func fields(of list: SmartTaskList) -> SyncFields {
        var fields = SyncFields()
        fields["name"] = .text(list.name)
        fields["rules"] = .text(list.rules)
        fields["sortOrder"] = .real(list.sortOrder)
        addDates(&fields, created: list.createdAt, updated: list.updatedAt, deleted: list.deletedAt)
        return fields
    }

    static func smartTaskList(id: UUID, fields: SyncFields) -> SmartTaskList {
        var list = SmartTaskList(id: id, name: "")
        list.name = fields.text("name") ?? ""
        list.rules = fields.text("rules") ?? "{}"
        list.sortOrder = fields.real("sortOrder") ?? 0
        readDates(fields, created: &list.createdAt, updated: &list.updatedAt, deleted: &list.deletedAt)
        return list
    }

    // MARK: - Clés des notes verrouillées

    static func fields(of lock: NoteLockRecord) -> SyncFields {
        var fields = SyncFields()
        fields["keys"] = .text(lock.keys)
        addDates(&fields, created: lock.createdAt, updated: lock.updatedAt, deleted: lock.deletedAt)
        return fields
    }

    static func noteLock(id: UUID, fields: SyncFields) -> NoteLockRecord {
        var lock = NoteLockRecord(ring: NoteKeyRing(text: fields.text("keys")))
        lock.id = id
        readDates(fields, created: &lock.createdAt, updated: &lock.updatedAt, deleted: &lock.deletedAt)
        return lock
    }

    // MARK: - Pièce jointe

    static func fields(of attachment: Attachment) -> SyncFields {
        var fields = SyncFields()
        fields["noteId"] = .id(attachment.noteId)
        fields["mimeType"] = .text(attachment.mimeType)
        // Le nom du fichier porte son extension (vidéo, son, PDF…), dont l'autre appareil a besoin pour l'ouvrir.
        fields["localFileName"] = .text(attachment.localFileName)
        fields["width"] = attachment.width.map { .integer(Int64($0)) }
        fields["height"] = attachment.height.map { .integer(Int64($0)) }
        addDates(&fields, created: attachment.createdAt, updated: attachment.updatedAt, deleted: attachment.deletedAt)
        return fields
    }

    static func attachment(id: UUID, fields: SyncFields, fileName: String) -> Attachment {
        // Le nom vient d'un autre appareil : seule son extension est gardée, après nettoyage. Sans nom, celui du magasin.
        let storedName = fields.text("localFileName")
            .flatMap { AttachmentStore.extensionOfStoredName($0, id: id) }
            .map { "\(id.uuidString).\($0)" } ?? fileName
        var attachment = Attachment(id: id, noteId: fields.uuid("noteId") ?? id, localFileName: storedName, mimeType: "image/jpeg")
        attachment.mimeType = fields.text("mimeType") ?? "image/jpeg"
        attachment.width = fields.integer("width")
        attachment.height = fields.integer("height")
        readDates(fields, created: &attachment.createdAt, updated: &attachment.updatedAt, deleted: &attachment.deletedAt)
        return attachment
    }

    // MARK: - Dates communes

    private static func addDates(_ fields: inout SyncFields, created: Date, updated: Date, deleted: Date?) {
        fields["createdAt"] = .date(created)
        fields["updatedAt"] = .date(updated)
        fields["deletedAt"] = deleted.map { .date($0) }
    }

    private static func readDates(_ fields: SyncFields, created: inout Date, updated: inout Date, deleted: inout Date?) {
        if let value = fields.date("createdAt") { created = value }
        if let value = fields.date("updatedAt") { updated = value }
        deleted = fields.date("deletedAt")
    }
}
