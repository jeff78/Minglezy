import Foundation
import GRDB

public enum SpaceError: Error, Equatable {
    /// Le rangement dépasserait les deux niveaux, ou viserait un projet.
    case invalidParent
    /// Un projet ne peut pas contenir d'autres espaces.
    case projectHasChildren
}

/// Tous les espaces vivants, avec le nombre de notes et de tâches ouvertes de chacun.
public struct SpaceOverview: Sendable, Equatable {
    public var tree: SpaceTree
    public var noteCounts: [UUID: Int]
    public var taskCounts: [UUID: Int]

    public init(tree: SpaceTree = SpaceTree(), noteCounts: [UUID: Int] = [:], taskCounts: [UUID: Int] = [:]) {
        self.tree = tree
        self.noteCounts = noteCounts
        self.taskCounts = taskCounts
    }
}

/// Ce que contient un espace : d'autres espaces, des tâches et des notes.
public struct SpaceContents: Sendable, Equatable {
    /// `nil` si l'espace n'existe plus ou est à la corbeille.
    public var space: Space?
    public var children: [Space]
    public var tasks: [TaskItem]
    public var doneTasks: [TaskItem]
    public var notes: [Note]
    public var noteCounts: [UUID: Int]
    public var taskCounts: [UUID: Int]

    public init(
        space: Space?,
        children: [Space] = [],
        tasks: [TaskItem] = [],
        doneTasks: [TaskItem] = [],
        notes: [Note] = [],
        noteCounts: [UUID: Int] = [:],
        taskCounts: [UUID: Int] = [:]
    ) {
        self.space = space
        self.children = children
        self.tasks = tasks
        self.doneTasks = doneTasks
        self.notes = notes
        self.noteCounts = noteCounts
        self.taskCounts = taskCounts
    }

    public var isEmpty: Bool {
        children.isEmpty && tasks.isEmpty && doneTasks.isEmpty && notes.isEmpty
    }
}

/// Lecture et écriture des dossiers et des projets.
public final class SpaceRepository: Sendable {
    private let database: AppDatabase

    public init(database: AppDatabase) {
        self.database = database
    }

    /// Insère l'espace ou met à jour celui qui porte le même identifiant.
    /// Refuse un rangement qui dépasserait les deux niveaux.
    public func save(_ space: Space) async throws {
        try await database.writer.write { db in
            let tree = SpaceTree(spaces: try Space.fetchAll(db))
            if space.kind == .project, !tree.children(of: space.id).isEmpty {
                throw SpaceError.projectHasChildren
            }
            if let parentId = space.parentId, let parent = tree.space(id: parentId), !tree.canMove(space, into: parent) {
                throw SpaceError.invalidParent
            }
            try space.save(db)
        }
    }

    /// Crée les dossiers, les projets et la note d'exemple d'un modèle de départ. Renvoie ce qui a été créé.
    @discardableResult
    public func install(_ template: StarterTemplate, now: Date = .now) async throws -> (spaces: [Space], note: Note?) {
        let plan = template.plan
        return try await database.writer.write { db in
            var spaces: [Space] = []
            for name in plan.folders {
                let folder = Space(kind: .folder, name: name, now: now)
                try folder.insert(db)
                spaces.append(folder)
            }
            for name in plan.projects {
                let project = Space(kind: .project, name: name, now: now)
                try project.insert(db)
                spaces.append(project)
            }
            var note: Note?
            if let example = plan.exampleNote {
                var created = Note(title: example.title, now: now)
                created.setBlocks(example.blocks)
                try created.insert(db)
                note = created
            }
            return (spaces, note)
        }
    }

    public func space(id: UUID) async throws -> Space? {
        try await database.reader.read { db in
            try Space.fetchOne(db, key: id)
        }
    }

    /// Range l'espace dans un dossier, ou à la racine quand `parentId` est `nil`.
    public func move(id: UUID, toParent parentId: UUID?, now: Date = .now) async throws {
        try await database.writer.write { db in
            let tree = SpaceTree(spaces: try Space.fetchAll(db))
            guard var space = tree.space(id: id) else { return }
            let parent = parentId.flatMap { tree.space(id: $0) }
            guard parentId == nil || parent != nil, tree.canMove(space, into: parent) else {
                throw SpaceError.invalidParent
            }
            space.parentId = parentId
            space.updatedAt = now
            try space.update(db)
        }
    }

    /// Suppression logique. Les notes, les tâches et les espaces qu'il contient ne sont pas touchés :
    /// ils s'affichent sans espace tant qu'il est à la corbeille, et y reviennent s'il est restauré.
    public func trash(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Space
                .filter(key: id)
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
    }

    /// Transforme une note en projet. Le projet prend le titre de la note et la contient,
    /// dans le même dossier si elle était rangée dans un dossier. Renvoie `nil` si la note n'a pas de titre exploitable.
    public func makeProject(fromNote id: UUID, now: Date = .now) async throws -> Space? {
        try await database.writer.write { db in
            guard var note = try Note.fetchOne(db, key: id), let name = note.suggestedTitle else { return nil }
            let project = try Self.insertProject(named: name, around: note.spaceId, in: db, now: now)
            note.spaceId = project.id
            note.updatedAt = now
            try note.update(db)
            return project
        }
    }

    /// Transforme une tâche en projet, de la même façon qu'une note.
    public func makeProject(fromTask id: UUID, now: Date = .now) async throws -> Space? {
        try await database.writer.write { db in
            guard var task = try TaskItem.fetchOne(db, key: id) else { return nil }
            let name = task.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let project = try Self.insertProject(named: name, around: task.spaceId, in: db, now: now)
            task.spaceId = project.id
            task.updatedAt = now
            try task.update(db)
            return project
        }
    }

    private static func insertProject(named name: String, around spaceId: UUID?, in db: Database, now: Date) throws -> Space {
        let tree = SpaceTree(spaces: try Space.fetchAll(db))
        let folder = spaceId.flatMap { tree.space(id: $0) }.flatMap { $0.kind == .folder && $0.parentId == nil ? $0 : nil }
        let project = Space(kind: .project, name: name, parentId: folder?.id, now: now)
        try project.insert(db)
        return project
    }

    // MARK: - Observation

    /// Les espaces et leurs effectifs, remis à jour à chaque changement de la base.
    public func observeOverview() -> AsyncValueObservation<SpaceOverview> {
        ValueObservation
            .tracking { db in
                let tree = SpaceTree(spaces: try Space.fetchAll(db))
                let counts = try Self.counts(db)
                return SpaceOverview(tree: tree, noteCounts: counts.notes, taskCounts: counts.tasks)
            }
            .values(in: database.reader)
    }

    /// Le contenu d'un espace. Les tâches ouvertes d'abord, les notes ensuite.
    public func observeContents(of id: UUID, doneLimit: Int = 30) -> AsyncValueObservation<SpaceContents> {
        ValueObservation
            .tracking { db in
                let tree = SpaceTree(spaces: try Space.fetchAll(db))
                let counts = try Self.counts(db)
                let aliveTasks = TaskItem.filter(Column("deletedAt") == nil && Column("spaceId") == id)
                let tasks =
                    try aliveTasks
                    .filter(Column("status") == TaskItem.Status.todo.rawValue)
                    .fetchAll(db)
                let doneTasks =
                    try aliveTasks
                    .filter(Column("status") == TaskItem.Status.done.rawValue)
                    .order(Column("completedAt").desc)
                    .limit(doneLimit)
                    .fetchAll(db)
                let notes =
                    try Note
                    .filter(Column("deletedAt") == nil && Column("spaceId") == id)
                    .filter(Column("title") != "" || Column("blocks") != "[]")
                    .order(Column("updatedAt").desc)
                    .fetchAll(db)
                return SpaceContents(
                    space: tree.space(id: id),
                    children: tree.children(of: id),
                    tasks: TaskGrouping.sections(for: tasks).flatMap(\.tasks),
                    doneTasks: doneTasks,
                    notes: notes,
                    noteCounts: counts.notes,
                    taskCounts: counts.tasks
                )
            }
            .values(in: database.reader)
    }

    /// Notes (non vides) et tâches ouvertes, comptées par espace.
    private static func counts(_ db: Database) throws -> (notes: [UUID: Int], tasks: [UUID: Int]) {
        func grouped(_ sql: String) throws -> [UUID: Int] {
            var result: [UUID: Int] = [:]
            for row in try Row.fetchAll(db, sql: sql) {
                if let id: UUID = row["spaceId"] { result[id] = row["total"] }
            }
            return result
        }
        let notes = try grouped(
            """
            SELECT spaceId, COUNT(*) AS total FROM note
            WHERE deletedAt IS NULL AND spaceId IS NOT NULL AND (title != '' OR blocks != '[]')
            GROUP BY spaceId
            """
        )
        let tasks = try grouped(
            """
            SELECT spaceId, COUNT(*) AS total FROM task
            WHERE deletedAt IS NULL AND status = 'todo' AND spaceId IS NOT NULL
            GROUP BY spaceId
            """
        )
        return (notes, tasks)
    }
}
