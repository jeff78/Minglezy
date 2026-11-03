import Foundation
import GRDB

/// Une tâche. Nommée `TaskItem` pour ne pas masquer `Task` de Swift Concurrency.
public struct TaskItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public enum Priority: Int, Codable, Sendable, CaseIterable, Comparable {
        case low = 1
        case normal = 2
        case high = 3

        public static func < (lhs: Priority, rhs: Priority) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    public enum Status: String, Codable, Sendable {
        case todo
        case done
    }

    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var title: String
    public var details: String
    public var dueAt: Date?
    public var reminderAt: Date?
    public var priority: Priority
    public var status: Status
    public var completedAt: Date?
    public var spaceId: UUID?
    /// Note d'origine quand la tâche vient d'une conversion.
    public var sourceNoteId: UUID?
    public var isFavorite: Bool

    public init(
        id: UUID = UUID(),
        title: String = "",
        details: String = "",
        dueAt: Date? = nil,
        reminderAt: Date? = nil,
        priority: Priority = .normal,
        status: Status = .todo,
        spaceId: UUID? = nil,
        sourceNoteId: UUID? = nil,
        isFavorite: Bool = false,
        now: Date = .now
    ) {
        self.id = id
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.title = title
        self.details = details
        self.dueAt = dueAt
        self.reminderAt = reminderAt
        self.priority = priority
        self.status = status
        self.completedAt = nil
        self.spaceId = spaceId
        self.sourceNoteId = sourceNoteId
        self.isFavorite = isFavorite
    }
}

extension TaskItem: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "task"
}
