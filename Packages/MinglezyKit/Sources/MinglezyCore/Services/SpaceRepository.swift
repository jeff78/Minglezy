import Foundation
import GRDB

public enum SpaceError: Error, Equatable {
    /// Le rangement dépasserait les deux niveaux.
    case invalidParent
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

/// Lecture et écriture des dossiers.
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
            if let parentId = space.parentId, let parent = tree.space(id: parentId), !tree.canMove(space, into: parent) {
                throw SpaceError.invalidParent
            }
            if let current = try Space.fetchOne(db, key: space.id), current.parentId != space.parentId {
                let from = try ShareResolver.info(forSpace: space.id, in: db)
                let into = try ShareResolver.info(forSpace: space.parentId, in: db)
                if from?.isReceived == true || into?.isReceived == true { throw SharedStructureError() }
            }
            // Un dossier partagé en lecture seule ne se modifie pas. Le propriétaire y range ce qu'il veut, les autres n'y déplacent rien.
            try ShareResolver.requireEditable(try ShareResolver.info(forSpace: space.id, in: db))
            if let parent = try ShareResolver.info(forSpace: space.parentId, in: db), parent.isReceived {
                try ShareResolver.requireEditable(parent)
            }
            try space.save(db)
        }
    }

    /// Crée les dossiers et la note d'exemple d'un modèle de départ. Renvoie ce qui a été créé.
    @discardableResult
    public func install(_ template: StarterTemplate, now: Date = .now) async throws -> (spaces: [Space], note: Note?) {
        let plan = template.plan
        return try await database.writer.write { db in
            var spaces: [Space] = []
            for name in plan.folders {
                let folder = Space(name: name, now: now)
                try folder.insert(db)
                spaces.append(folder)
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
            // Le rangement d'un dossier partagé est au propriétaire, et on ne met pas son dossier dans celui de quelqu'un d'autre.
            let current = try ShareResolver.info(forSpace: id, in: db)
            let target = try ShareResolver.info(forSpace: parentId, in: db)
            if current?.isReceived == true || target?.isReceived == true { throw SharedStructureError() }
            // Un dossier déjà partagé à part ne peut pas entrer dans un dossier partagé.
            if try ShareInfo.fetchOne(db, key: id) != nil, target != nil { throw ShareConflictError() }
            space.parentId = parentId
            space.updatedAt = now
            try space.update(db)
        }
    }

    /// Suppression logique. Les notes, les tâches et les espaces qu'il contient ne sont pas touchés :
    /// ils s'affichent sans espace tant qu'il est à la corbeille, et y reviennent s'il est restauré.
    /// Épingle un dossier en tête de la liste, ou le désépingle (décision D80).
    public func setPinned(_ isPinned: Bool, id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Space
                .filter(key: id)
                .updateAll(db, Column("isPinned").set(to: isPinned), Column("updatedAt").set(to: now))
        }
    }

    /// Les dossiers qu'on peut mettre à la corbeille : ceux qui sont à soi. Un dossier reçu se quitte (`SharingControlling.leave`).
    static func trashableIds(_ ids: [UUID], in db: Database) throws -> [UUID] {
        try ids.filter { try ShareResolver.removalOfSpace(id: $0, try ShareResolver.info(forSpace: $0, in: db)) == .trash }
    }

    public func trash(id: UUID, now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Space
                .filter(keys: try Self.trashableIds([id], in: db))
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
    }

    /// Plusieurs dossiers à la fois, pour la sélection dans la liste des dossiers (D111). Comme pour un seul, leur contenu n'est
    /// pas touché.
    public func trash(ids: [UUID], now: Date = .now) async throws {
        try await database.writer.write { db in
            _ =
                try Space
                .filter(keys: try Self.trashableIds(ids, in: db))
                .filter(Column("deletedAt") == nil)
                .updateAll(db, Column("deletedAt").set(to: now), Column("updatedAt").set(to: now))
        }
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

    /// Le contenu d'un espace. Les tâches ouvertes d'abord, les notes ensuite, puis toutes les tâches terminées (D100).
    public func observeContents(of id: UUID) -> AsyncValueObservation<SpaceContents> {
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
                    tasks: TaskGrouping.folderOrder(for: tasks),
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
