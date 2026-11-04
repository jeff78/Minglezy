import Foundation
import GRDB

/// Les suggestions déjà ignorées, pour ne pas les reproposer. Gardées sur l'appareil, les plus anciennes sont oubliées.
public struct IgnoredSuggestions: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "ignoredSuggestions"
    private let capacity = 300

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func contains(_ suggestion: Suggestion) -> Bool {
        (defaults.stringArray(forKey: key) ?? []).contains(suggestion.id)
    }

    public func insert(_ suggestion: Suggestion) {
        var ids = defaults.stringArray(forKey: key) ?? []
        guard !ids.contains(suggestion.id) else { return }
        ids.append(suggestion.id)
        defaults.set(Array(ids.suffix(capacity)), forKey: key)
    }
}

/// Cherche une suggestion pour une note et l'applique si l'utilisateur l'accepte.
public final class SuggestionService: Sendable {
    private let database: AppDatabase
    private let notes: NoteRepository
    private let tasks: TaskRepository
    private let providers: [any SuggestionProvider]
    private let ignored: IgnoredSuggestions

    public init(
        database: AppDatabase,
        notes: NoteRepository,
        tasks: TaskRepository,
        providers: [any SuggestionProvider] = [RuleBasedSuggestionProvider()],
        ignored: IgnoredSuggestions = IgnoredSuggestions()
    ) {
        self.database = database
        self.notes = notes
        self.tasks = tasks
        self.providers = providers
        self.ignored = ignored
    }

    /// Une suggestion pour cette note, ou `nil` s'il n'y en a pas, si la note est vide ou supprimée,
    /// ou si celle qu'on lui proposerait a déjà été ignorée.
    public func suggestion(forNote id: UUID, now: Date = .now, calendar: Calendar = .current) async -> Suggestion? {
        guard let (note, context) = try? await load(noteId: id, now: now, calendar: calendar) else { return nil }
        for provider in providers {
            if let suggestion = await provider.suggestion(for: note, context: context), !ignored.contains(suggestion) {
                return suggestion
            }
        }
        return nil
    }

    private func load(noteId: UUID, now: Date, calendar: Calendar) async throws -> (Note, SuggestionContext)? {
        try await database.reader.read { db in
            guard let note = try Note.fetchOne(db, key: noteId), note.deletedAt == nil, !note.isBlank else { return nil }
            let tree = SpaceTree(spaces: try Space.fetchAll(db))
            let hasTasks =
                try TaskItem
                .filter(Column("sourceNoteId") == noteId && Column("deletedAt") == nil)
                .fetchCount(db) > 0
            let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
            let recent = try UUID.fetchOne(
                db,
                sql: """
                    SELECT spaceId FROM (
                        SELECT spaceId, updatedAt FROM note
                            WHERE spaceId IS NOT NULL AND deletedAt IS NULL AND id != ? AND updatedAt >= ?
                        UNION ALL
                        SELECT spaceId, updatedAt FROM task
                            WHERE spaceId IS NOT NULL AND deletedAt IS NULL AND updatedAt >= ?
                    ) ORDER BY updatedAt DESC LIMIT 1
                    """,
                arguments: [noteId, weekAgo, weekAgo]
            )
            return (note, SuggestionContext(spaces: tree, recentSpaceId: recent, hasTasksFromNote: hasTasks, now: now, calendar: calendar))
        }
    }

    /// L'utilisateur a ignoré la suggestion : elle ne reviendra pas pour cette note.
    public func ignore(_ suggestion: Suggestion) {
        ignored.insert(suggestion)
    }

    /// L'utilisateur a accepté : la note est rangée ou les tâches sont créées, avec le lien vers la note d'origine.
    public func accept(_ suggestion: Suggestion, now: Date = .now, calendar: Calendar = .current) async throws {
        switch suggestion.kind {
        case .moveToSpace(let spaceId, _):
            try await notes.move(id: suggestion.noteId, to: spaceId, now: now)
        case .createTasks(let titles):
            let spaceId = try await notes.note(id: suggestion.noteId)?.spaceId
            for title in titles {
                try await tasks.save(TaskItem(title: title, spaceId: spaceId, sourceNoteId: suggestion.noteId, now: now))
            }
        case .createTask(let title, let dueDate):
            let spaceId = try await notes.note(id: suggestion.noteId)?.spaceId
            try await tasks.save(
                TaskItem(
                    title: title,
                    dueAt: calendar.startOfDay(for: dueDate),
                    spaceId: spaceId,
                    sourceNoteId: suggestion.noteId,
                    now: now
                )
            )
        }
    }
}
