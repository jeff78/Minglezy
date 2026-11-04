import Foundation
import GRDB
import Testing

@testable import MinglezyCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)

private func daysAgo(_ days: Int) -> Date {
    now.addingTimeInterval(-Double(days) * 86_400)
}

/// Une note qui a du contenu, donc visible dans les listes.
private func note(_ title: String, spaceId: UUID? = nil) -> Note {
    Note(title: title, blocks: #"[{"kind":"paragraph","text":"texte"}]"#, plainText: "texte", spaceId: spaceId, now: now)
}

@Suite("Arbre des espaces")
struct SpaceTreeTests {
    @Test("Les espaces sont classés par nom, les enfants sous leur dossier")
    func ordering() {
        let travel = Space(kind: .folder, name: "Voyages", now: now)
        let home = Space(kind: .project, name: "Maison", now: now)
        let rome = Space(kind: .project, name: "Rome", parentId: travel.id, now: now)
        let tree = SpaceTree(spaces: [travel, rome, home])

        #expect(tree.roots.map(\.name) == ["Maison", "Voyages"])
        #expect(tree.children(of: travel.id).map(\.name) == ["Rome"])
        #expect(tree.flattened.map(\.depth) == [0, 0, 1])
    }

    @Test("Un espace dont le dossier est à la corbeille remonte à la racine")
    func orphanGoesToRoot() {
        var folder = Space(kind: .folder, name: "Ancien", now: now)
        let child = Space(kind: .project, name: "Resté", parentId: folder.id, now: now)
        folder.deletedAt = now
        let tree = SpaceTree(spaces: [folder, child])

        #expect(tree.roots.map(\.name) == ["Resté"])
        #expect(tree.space(id: folder.id) == nil)
    }

    @Test("On ne range que dans un dossier racine, sur deux niveaux au plus")
    func depthRules() {
        let root = Space(kind: .folder, name: "Racine", now: now)
        let inner = Space(kind: .folder, name: "Interne", parentId: root.id, now: now)
        let project = Space(kind: .project, name: "Projet", now: now)
        let parentFolder = Space(kind: .folder, name: "Avec enfant", now: now)
        let child = Space(kind: .project, name: "Enfant", parentId: parentFolder.id, now: now)
        let tree = SpaceTree(spaces: [root, inner, project, parentFolder, child])

        #expect(tree.canMove(project, into: root))
        #expect(tree.canMove(project, into: nil))
        #expect(!tree.canMove(project, into: inner), "Un dossier déjà rangé ne reçoit rien")
        #expect(!tree.canMove(project, into: project), "Un projet ne contient pas d'espaces")
        #expect(!tree.canMove(root, into: root), "Pas dans soi-même")
        #expect(!tree.canMove(parentFolder, into: root), "Un dossier qui contient déjà des espaces ne descend pas")
        #expect(tree.parentChoices(for: project).map(\.name).sorted() == ["Avec enfant", "Racine"])
    }
}

@Suite("Espaces en base")
struct SpaceRepositoryTests {
    @Test("Un espace enregistré est relu à l'identique")
    func saveAndFetch() async throws {
        let services = try AppServices.inMemory()
        let space = Space(kind: .project, name: "Déménagement", status: .done, now: now)
        try await services.spaces.save(space)

        #expect(try await services.spaces.space(id: space.id) == space)
    }

    @Test("Un projet ne peut pas contenir d'espaces, et un dossier ne se range pas deux fois")
    func saveRefusesInvalidNesting() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(kind: .folder, name: "Dossier", now: now)
        let child = Space(kind: .project, name: "Enfant", parentId: folder.id, now: now)
        try await services.spaces.save(folder)
        try await services.spaces.save(child)

        var asProject = folder
        asProject.kind = .project
        await #expect(throws: SpaceError.projectHasChildren) { try await services.spaces.save(asProject) }

        let deep = Space(kind: .folder, name: "Dans un projet", parentId: child.id, now: now)
        await #expect(throws: SpaceError.invalidParent) { try await services.spaces.save(deep) }
    }

    @Test("Déplacer un espace dans un dossier, puis le remonter à la racine")
    func moveSpace() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(kind: .folder, name: "Dossier", now: now)
        let project = Space(kind: .project, name: "Projet", now: now)
        try await services.spaces.save(folder)
        try await services.spaces.save(project)

        try await services.spaces.move(id: project.id, toParent: folder.id, now: now)
        #expect(try await services.spaces.space(id: project.id)?.parentId == folder.id)

        await #expect(throws: SpaceError.invalidParent) {
            try await services.spaces.move(id: folder.id, toParent: project.id, now: now)
        }

        try await services.spaces.move(id: project.id, toParent: nil, now: now)
        #expect(try await services.spaces.space(id: project.id)?.parentId == nil)
    }

    @Test("Déplacer une note et une tâche dans un espace, et les en sortir")
    func moveItems() async throws {
        let services = try AppServices.inMemory()
        let space = Space(kind: .folder, name: "Dossier", now: now)
        let item = note("Idée")
        let task = TaskItem(title: "Appeler", now: now)
        try await services.spaces.save(space)
        try await services.notes.save(item)
        try await services.tasks.save(task)

        try await services.notes.move(id: item.id, to: space.id, now: now)
        try await services.tasks.move(id: task.id, to: space.id, now: now)
        #expect(try await services.notes.note(id: item.id)?.spaceId == space.id)
        #expect(try await services.tasks.task(id: task.id)?.spaceId == space.id)

        try await services.notes.move(id: item.id, to: nil, now: now)
        #expect(try await services.notes.note(id: item.id)?.spaceId == nil)
    }

    @Test("Le contenu d'un projet donne les tâches ouvertes, les terminées et les notes")
    func contents() async throws {
        let services = try AppServices.inMemory()
        let project = Space(kind: .project, name: "Projet", now: now)
        try await services.spaces.save(project)
        try await services.notes.save(note("Une note", spaceId: project.id))
        try await services.notes.save(note("Ailleurs"))
        try await services.tasks.save(TaskItem(title: "Ouverte", spaceId: project.id, now: now))
        let done = TaskItem(title: "Finie", spaceId: project.id, now: now)
        try await services.tasks.save(done)
        try await services.tasks.setDone(true, id: done.id, now: now)

        var iterator = services.spaces.observeContents(of: project.id).makeAsyncIterator()
        let contents = try #require(try await iterator.next())

        #expect(contents.space == project)
        #expect(contents.notes.map(\.title) == ["Une note"])
        #expect(contents.tasks.map(\.title) == ["Ouverte"])
        #expect(contents.doneTasks.map(\.title) == ["Finie"])
        #expect(contents.noteCounts[project.id] == 1)
        #expect(contents.taskCounts[project.id] == 1, "Seules les tâches ouvertes sont comptées")
    }

    @Test("Supprimer un espace ne touche pas à son contenu, qui revient avec lui")
    func trashKeepsContents() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(kind: .folder, name: "Dossier", now: now)
        let item = note("Reste là", spaceId: folder.id)
        try await services.spaces.save(folder)
        try await services.notes.save(item)

        try await services.spaces.trash(id: folder.id, now: now)

        var overview = services.spaces.observeOverview().makeAsyncIterator()
        #expect(try #require(try await overview.next()).tree.roots.isEmpty)
        #expect(try await services.notes.note(id: item.id)?.deletedAt == nil)
        #expect(try await services.notes.note(id: item.id)?.spaceId == folder.id)

        try await services.trash.restoreSpace(id: folder.id, now: now)
        var again = services.spaces.observeOverview().makeAsyncIterator()
        let restored = try #require(try await again.next())
        #expect(restored.tree.roots.map(\.id) == [folder.id])
        #expect(restored.noteCounts[folder.id] == 1)
    }
}

@Suite("Conversion en projet")
struct ProjectConversionTests {
    @Test("Une note devient un projet qui la contient")
    func noteToProject() async throws {
        let services = try AppServices.inMemory()
        let item = note("Voyage à Rome")
        try await services.notes.save(item)

        let project = try #require(try await services.spaces.makeProject(fromNote: item.id, now: now))

        #expect(project.kind == .project)
        #expect(project.name == "Voyage à Rome")
        #expect(project.parentId == nil)
        #expect(try await services.notes.note(id: item.id)?.spaceId == project.id, "La note est conservée dans le projet")
    }

    @Test("Le projet prend la place de l'élément : dans le même dossier")
    func projectStaysInFolder() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(kind: .folder, name: "Voyages", now: now)
        let task = TaskItem(title: "Préparer l'été", spaceId: folder.id, now: now)
        try await services.spaces.save(folder)
        try await services.tasks.save(task)

        let project = try #require(try await services.spaces.makeProject(fromTask: task.id, now: now))

        #expect(project.parentId == folder.id)
        #expect(project.name == "Préparer l'été")
        #expect(try await services.tasks.task(id: task.id)?.spaceId == project.id)
    }

    @Test("Un élément dans un projet donne un projet à la racine")
    func projectFromItemInProject() async throws {
        let services = try AppServices.inMemory()
        let outer = Space(kind: .project, name: "Grand projet", now: now)
        let item = note("Sous-idée", spaceId: outer.id)
        try await services.spaces.save(outer)
        try await services.notes.save(item)

        let project = try #require(try await services.spaces.makeProject(fromNote: item.id, now: now))
        #expect(project.parentId == nil)
    }

    @Test("Une note sans titre prend sa première ligne, une note vide ne donne rien")
    func titleFallback() async throws {
        let services = try AppServices.inMemory()
        let untitled = Note(blocks: "[]", plainText: "Première ligne\nSuite", now: now)
        let blank = Note(now: now)
        try await services.notes.save(untitled)
        try await services.notes.save(blank)

        #expect(try await services.spaces.makeProject(fromNote: untitled.id, now: now)?.name == "Première ligne")
        #expect(try await services.spaces.makeProject(fromNote: blank.id, now: now) == nil)
    }
}

@Suite("Favoris")
struct FavoriteTests {
    @Test("Les notes et les tâches en favori sont listées, les supprimées non")
    func favorites() async throws {
        let services = try AppServices.inMemory()
        let starred = note("En favori")
        let plain = note("Ordinaire")
        let task = TaskItem(title: "Tâche favorite", now: now)
        try await services.notes.save(starred)
        try await services.notes.save(plain)
        try await services.tasks.save(task)

        try await services.notes.setFavorite(true, id: starred.id, now: now)
        try await services.tasks.setFavorite(true, id: task.id, now: now)

        var notes = services.notes.observeFavorites().makeAsyncIterator()
        var tasks = services.tasks.observeFavorites().makeAsyncIterator()
        #expect(try #require(try await notes.next()).map(\.title) == ["En favori"])
        #expect(try #require(try await tasks.next()).map(\.title) == ["Tâche favorite"])

        try await services.notes.trash(id: starred.id, now: now)
        var after = services.notes.observeFavorites().makeAsyncIterator()
        #expect(try #require(try await after.next()).isEmpty)

        try await services.notes.setFavorite(false, id: plain.id, now: now)
        #expect(try await services.notes.note(id: plain.id)?.isFavorite == false)
    }
}

@Suite("Corbeille")
struct TrashTests {
    @Test("La corbeille montre ce qui a été supprimé depuis moins de 30 jours")
    func listsRecentDeletions() async throws {
        let services = try AppServices.inMemory()
        let recent = note("Récente")
        let old = note("Ancienne")
        let task = TaskItem(title: "Tâche", now: now)
        let space = Space(kind: .folder, name: "Dossier", now: now)
        try await services.notes.save(recent)
        try await services.notes.save(old)
        try await services.tasks.save(task)
        try await services.spaces.save(space)

        try await services.notes.trash(id: recent.id, now: daysAgo(3))
        try await services.notes.trash(id: old.id, now: daysAgo(40))
        try await services.tasks.trash(id: task.id, now: daysAgo(1))
        try await services.spaces.trash(id: space.id, now: daysAgo(2))

        var iterator = services.trash.observe(now: now).makeAsyncIterator()
        let contents = try #require(try await iterator.next())
        #expect(contents.notes.map(\.title) == ["Récente"])
        #expect(contents.tasks.map(\.title) == ["Tâche"])
        #expect(contents.spaces.map(\.name) == ["Dossier"])
    }

    @Test("Restaurer une note la remet dans les récentes")
    func restoreNote() async throws {
        let services = try AppServices.inMemory()
        let item = note("À récupérer")
        try await services.notes.save(item)
        try await services.notes.trash(id: item.id, now: daysAgo(2))

        try await services.trash.restoreNote(id: item.id, now: now)

        var recents = services.notes.observeRecent().makeAsyncIterator()
        #expect(try #require(try await recents.next()).map(\.title) == ["À récupérer"])
        var trash = services.trash.observe(now: now).makeAsyncIterator()
        #expect(try #require(try await trash.next()).isEmpty)
    }

    @Test("Restaurer une tâche reprogramme son rappel")
    func restoreTaskRestoresReminder() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let task = TaskItem(title: "RDV", reminderAt: now.addingTimeInterval(86_400), now: now)
        try await services.tasks.save(task)
        try await services.tasks.trash(id: task.id, now: now)
        let before = spy.calls.count

        try await services.trash.restoreTask(id: task.id, now: now)

        #expect(try await services.tasks.task(id: task.id)?.deletedAt == nil)
        #expect(spy.calls.count == before + 1, "Le rappel est resynchronisé")
        #expect(spy.calls.last?.deletedAt == nil)
        #expect(spy.calls.last?.id == task.id)
    }

    @Test("La purge supprime pour de bon ce qui dépasse 30 jours, et pas le reste")
    func purge() async throws {
        let services = try AppServices.inMemory()
        let old = note("Périmée")
        let recent = note("Récente")
        let oldTask = TaskItem(title: "Vieille tâche", now: now)
        let space = Space(kind: .folder, name: "Vieux dossier", now: now)
        let inside = note("Dans le vieux dossier", spaceId: space.id)
        try await services.notes.save(old)
        try await services.notes.save(recent)
        try await services.notes.save(inside)
        try await services.tasks.save(oldTask)
        try await services.spaces.save(space)

        let imageId = UUID()
        try services.attachments.write(Data([1, 2, 3]), id: imageId)
        try await services.database.writer.write { db in
            try Attachment(
                id: imageId,
                noteId: old.id,
                localFileName: services.attachments.fileName(for: imageId),
                mimeType: "image/jpeg",
                width: 1,
                height: 1
            ).insert(db)
        }

        try await services.notes.trash(id: old.id, now: daysAgo(31))
        try await services.notes.trash(id: recent.id, now: daysAgo(29))
        try await services.tasks.trash(id: oldTask.id, now: daysAgo(45))
        try await services.spaces.trash(id: space.id, now: daysAgo(60))

        let removed = try await services.trash.purgeExpired(now: now)

        #expect(removed == 3)
        #expect(try await services.notes.note(id: old.id) == nil)
        #expect(try await services.tasks.task(id: oldTask.id) == nil)
        #expect(try await services.spaces.space(id: space.id) == nil)
        #expect(try await services.notes.note(id: recent.id) != nil, "29 jours : encore récupérable")
        #expect(services.attachments.data(for: imageId) == nil, "L'image d'une note purgée est effacée")
        #expect(try await services.notes.note(id: inside.id)?.spaceId == nil, "Rien ne pointe vers un espace disparu")
    }
}
