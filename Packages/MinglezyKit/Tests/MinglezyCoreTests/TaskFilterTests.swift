import Foundation
import Testing

@testable import MinglezyCore

/// Deux dossiers de premier niveau, dont « Clients » qui contient « Devis », et un dossier sans tâche.
private struct Fixture {
    let clients = Space(name: "Clients")
    let personal = Space(name: "Perso")
    let empty = Space(name: "Vide")
    let quotes: Space
    let tree: SpaceTree

    init() {
        let clients = clients
        quotes = Space(name: "Devis", parentId: clients.id)
        tree = SpaceTree(spaces: [clients, personal, empty, quotes])
    }

    func task(in space: Space?, status: TaskItem.Status = .todo) -> TaskItem {
        TaskItem(title: "Une tâche", status: status, spaceId: space?.id)
    }
}

@Suite("Filtre des tâches par espace")
struct TaskFolderFilterTests {
    @Test("Toutes les tâches passent sans filtre")
    func allKeepsEverything() {
        let fixture = Fixture()
        for task in [fixture.task(in: nil), fixture.task(in: fixture.clients), fixture.task(in: fixture.quotes)] {
            #expect(TaskFolderFilter.all.includes(task, in: fixture.tree))
        }
    }

    @Test("Un dossier garde ses tâches et celles de ses sous-dossiers")
    func folderIncludesItsChildren() {
        let fixture = Fixture()
        let filter = TaskFolderFilter.space(fixture.clients.id)
        #expect(filter.includes(fixture.task(in: fixture.clients), in: fixture.tree))
        #expect(filter.includes(fixture.task(in: fixture.quotes), in: fixture.tree))
        #expect(!filter.includes(fixture.task(in: fixture.personal), in: fixture.tree))
        #expect(!filter.includes(fixture.task(in: nil), in: fixture.tree))
    }

    @Test("Un sous-dossier ne garde que ses propres tâches")
    func childDoesNotIncludeItsParent() {
        let fixture = Fixture()
        let filter = TaskFolderFilter.space(fixture.quotes.id)
        #expect(filter.includes(fixture.task(in: fixture.quotes), in: fixture.tree))
        #expect(!filter.includes(fixture.task(in: fixture.clients), in: fixture.tree))
    }

    @Test("Sans espace garde les tâches non rangées et celles dont l'espace a disparu")
    func unfiledIncludesOrphans() {
        let fixture = Fixture()
        var trashed = fixture.personal
        trashed.deletedAt = .now
        let tree = SpaceTree(spaces: [fixture.clients, trashed])

        #expect(TaskFolderFilter.unfiled.includes(fixture.task(in: nil), in: tree))
        #expect(TaskFolderFilter.unfiled.includes(fixture.task(in: fixture.personal), in: tree))
        #expect(!TaskFolderFilter.unfiled.includes(fixture.task(in: fixture.clients), in: tree))
    }

    @Test("Un espace supprimé ne cache plus rien")
    func missingSpaceFallsBackToAll() {
        let fixture = Fixture()
        let gone = TaskFolderFilter.space(UUID())
        #expect(gone.resolved(in: fixture.tree) == .all)
        #expect(TaskFolderFilter.space(fixture.clients.id).resolved(in: fixture.tree) == .space(fixture.clients.id))
        #expect(TaskFolderFilter.unfiled.resolved(in: fixture.tree) == .unfiled)
        #expect(TaskFolderFilter.all.resolved(in: fixture.tree) == .all)
    }

    @Test("Seul un espace choisi a un identifiant")
    func spaceIdOnlyForASpace() {
        let id = UUID()
        #expect(TaskFolderFilter.space(id).spaceId == id)
        #expect(TaskFolderFilter.all.spaceId == nil)
        #expect(TaskFolderFilter.unfiled.spaceId == nil)
    }
}

@Suite("Puces de filtre des tâches")
struct TaskFolderChipsTests {
    @Test("Une puce par dossier de premier niveau qui a des tâches ouvertes")
    func oneChipPerBusyFolder() {
        let fixture = Fixture()
        let chips = TaskFolderChips(
            openTasks: [fixture.task(in: fixture.personal), fixture.task(in: fixture.clients)],
            in: fixture.tree
        )
        #expect(chips.folders.map(\.name) == ["Clients", "Perso"])
        #expect(chips.isVisible)
        #expect(!chips.hasUnfiled)
    }

    @Test("Une tâche de sous-dossier donne sa puce au dossier de premier niveau")
    func childTaskShowsItsParent() {
        let fixture = Fixture()
        let chips = TaskFolderChips(openTasks: [fixture.task(in: fixture.quotes)], in: fixture.tree)
        #expect(chips.folders.map(\.name) == ["Clients"])
    }

    @Test("Un dossier sans tâche ouverte n'a pas de puce")
    func emptyFolderHasNoChip() {
        let fixture = Fixture()
        let chips = TaskFolderChips(openTasks: [fixture.task(in: fixture.clients)], in: fixture.tree)
        #expect(!chips.folders.contains(fixture.empty))
        #expect(!chips.folders.contains(fixture.personal))
    }

    @Test("Les tâches non rangées ajoutent la puce Sans espace")
    func unfiledChip() {
        let fixture = Fixture()
        let chips = TaskFolderChips(
            openTasks: [fixture.task(in: nil), fixture.task(in: fixture.clients)],
            in: fixture.tree
        )
        #expect(chips.hasUnfiled)
        #expect(chips.isVisible)
    }

    @Test("Sans tâche rangée, la rangée de puces n'apparaît pas")
    func hiddenWhenThereIsNothingToChoose() {
        let fixture = Fixture()
        #expect(!TaskFolderChips(openTasks: [], in: fixture.tree).isVisible)
        #expect(!TaskFolderChips(openTasks: [fixture.task(in: nil)], in: fixture.tree).isVisible)
    }

    @Test("Le choix en cours reste proposé quand sa dernière tâche est faite")
    func selectionIsKept() {
        let fixture = Fixture()
        let chips = TaskFolderChips(
            openTasks: [fixture.task(in: fixture.personal)],
            in: fixture.tree,
            keeping: .space(fixture.clients.id)
        )
        #expect(chips.folders.map(\.name) == ["Clients", "Perso"])

        let unfiled = TaskFolderChips(openTasks: [], in: fixture.tree, keeping: .unfiled)
        #expect(unfiled.isVisible)
        #expect(unfiled.hasUnfiled)
    }

    @Test("Un sous-dossier dont le parent est à la corbeille remonte et garde sa puce")
    func orphanedChildBecomesAFolder() {
        let fixture = Fixture()
        var trashed = fixture.clients
        trashed.deletedAt = .now
        let tree = SpaceTree(spaces: [trashed, fixture.quotes, fixture.personal])
        let chips = TaskFolderChips(openTasks: [fixture.task(in: fixture.quotes)], in: tree)
        #expect(chips.folders.map(\.name) == ["Devis"])
    }
}
