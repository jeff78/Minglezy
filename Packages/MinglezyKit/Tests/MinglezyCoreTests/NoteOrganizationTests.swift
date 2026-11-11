import Foundation
import Testing

@testable import MinglezyCore

private let reference = Date(timeIntervalSince1970: 1_790_000_000)
private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
    return calendar
}()

private func item(
    _ title: String,
    modified: TimeInterval = 0,
    created: TimeInterval = 0,
    pinned: Bool = false,
    tags: [String] = [],
    spaceId: UUID? = nil
) -> NoteListItem {
    NoteListItem(
        title: title,
        createdAt: reference.addingTimeInterval(created),
        updatedAt: reference.addingTimeInterval(modified),
        spaceId: spaceId,
        isFavorite: pinned,
        tags: tags
    )
}

@Suite("Étiquettes")
struct NoteTagsTests {
    @Test("Un mot précédé d'un dièse est une étiquette, en minuscules et sans doublon")
    func basic() {
        #expect(NoteTags.tags(in: "Idée #Voyage et #voyage puis #Été_2027") == ["voyage", "été_2027"])
    }

    @Test("Un dièse seul, un titre Markdown ou un numéro ne sont pas des étiquettes")
    func notTags() {
        #expect(NoteTags.tags(in: "# Titre\n## Sous-titre\nTâche n°1 #1 #2027 # seul a#b").isEmpty)
    }

    @Test("Une étiquette compte au début du texte, après un retour à la ligne ou une parenthèse")
    func positions() {
        #expect(NoteTags.tags(in: "#début\nfin (#parenthèse) mot#collé") == ["début", "parenthèse"])
    }

    @Test("La ponctuation finale n'en fait pas partie")
    func punctuation() {
        #expect(NoteTags.tags(in: "Voir #projet, #urgent. Et #fin!") == ["projet", "urgent", "fin"])
    }

    @Test("Pas de dièse, pas d'étiquette")
    func none() {
        #expect(NoteTags.tags(in: "Rien à signaler").isEmpty)
    }
}

@Suite("Beaucoup d'étiquettes")
struct VisibleTagsTests {
    private func counts(_ number: Int) -> [TagCount] {
        (1 ... number).map { TagCount(tag: "tag\($0)", count: 100 - $0) }
    }

    @Test("Jusqu'au seuil, toutes les étiquettes sont montrées")
    func belowThreshold() {
        let all = counts(12)
        let result = TagCount.visible(from: all)
        #expect(result.shown == all)
        #expect(result.hidden == 0)
    }

    @Test("Au-delà, les plus utilisées, et le reste est compté")
    func aboveThreshold() {
        let result = TagCount.visible(from: counts(50))
        #expect(result.shown.map(\.tag) == (1 ... 8).map { "tag\($0)" })
        #expect(result.hidden == 42)
    }

    @Test("Une étiquette choisie reste visible même si elle est peu utilisée")
    func selectedStaysVisible() {
        let result = TagCount.visible(from: counts(50), selected: ["tag40", "tag2", "inconnue"])
        #expect(result.shown.map(\.tag) == (1 ... 8).map { "tag\($0)" } + ["tag40"])
        #expect(result.hidden == 41)
    }

    @Test("Le seuil et la limite se règlent")
    func custom() {
        let result = TagCount.visible(from: counts(5), limit: 2, threshold: 3)
        #expect(result.shown.count == 2 && result.hidden == 3)
    }
}

@Suite("Filtres de notes")
struct NoteFilterTests {
    private let work: Space
    private let tree: SpaceTree

    init() {
        let work = Space(name: "Travail")
        self.work = work
        tree = SpaceTree(spaces: [work, Space(name: "Sous-dossier", parentId: work.id)])
    }

    @Test("Un filtre vide garde tout")
    func empty() {
        let items = [item("A"), item("B", tags: ["x"])]
        #expect(NoteFilter().apply(to: items, tree: tree) == items)
        #expect(NoteFilter().isEmpty)
    }

    @Test("Toutes les étiquettes, ou au moins une")
    func tags() {
        let both = item("Les deux", tags: ["a", "b"])
        let onlyA = item("A seule", tags: ["a"])
        let none = item("Aucune")
        var filter = NoteFilter()
        filter.tags = ["a", "b"]
        #expect(filter.apply(to: [both, onlyA, none], tree: tree) == [both])
        filter.tagMatch = .any
        #expect(filter.apply(to: [both, onlyA, none], tree: tree) == [both, onlyA])
    }

    @Test("Un dossier garde ses notes et celles de ses sous-dossiers")
    func folder() {
        let child = tree.children(of: work.id)[0]
        let inWork = item("Dans le dossier", spaceId: work.id)
        let inChild = item("Dans le sous-dossier", spaceId: child.id)
        let elsewhere = item("Ailleurs", spaceId: UUID())
        let nowhere = item("Nulle part")
        var filter = NoteFilter()
        filter.spaceId = work.id
        #expect(filter.apply(to: [inWork, inChild, elsewhere, nowhere], tree: tree) == [inWork, inChild])
    }

    @Test("Un dossier supprimé ne garde aucune note")
    func missingFolder() {
        var filter = NoteFilter()
        filter.spaceId = UUID()
        #expect(filter.apply(to: [item("A", spaceId: UUID())], tree: tree).isEmpty)
    }

    @Test("Épinglées, cases, images et tableaux")
    func flags() {
        var withAll = item("Tout", pinned: true)
        withAll.hasChecklist = true
        withAll.hasTables = true
        withAll.firstImageId = UUID()
        withAll.hasAttachments = true
        let plain = item("Simple")
        for keyPath in [\NoteFilter.pinnedOnly, \.hasChecklist, \.hasImages, \.hasTables, \.hasAttachments] {
            var filter = NoteFilter()
            filter[keyPath: keyPath] = true
            #expect(filter.apply(to: [withAll, plain], tree: tree) == [withAll])
        }
    }

    @Test("Les périodes de modification et de création")
    func windows() {
        let day: TimeInterval = 86_400
        let fresh = item("Récente", modified: -3600, created: -40 * day)
        let week = item("Cette semaine", modified: -3 * day, created: -3 * day)
        let old = item("Ancienne", modified: -400 * day, created: -400 * day)
        var filter = NoteFilter()
        filter.modified = .week
        #expect(filter.apply(to: [fresh, week, old], tree: tree, now: reference, calendar: calendar) == [fresh, week])
        filter.modified = nil
        filter.created = .month
        #expect(filter.apply(to: [fresh, week, old], tree: tree, now: reference, calendar: calendar) == [week])
        filter.created = .year
        #expect(filter.apply(to: [fresh, week, old], tree: tree, now: reference, calendar: calendar) == [fresh, week])
    }

    @Test("Les critères se cumulent")
    func combined() {
        let match = item("Oui", pinned: true, tags: ["a"])
        let wrongTag = item("Non", pinned: true, tags: ["b"])
        let notPinned = item("Non aussi", tags: ["a"])
        var filter = NoteFilter()
        filter.tags = ["a"]
        filter.pinnedOnly = true
        #expect(filter.apply(to: [match, wrongTag, notPinned], tree: tree) == [match])
        #expect(filter.activeCount == 2)
    }

    @Test("Les critères survivent au JSON, un champ inconnu ou illisible n'en pose pas")
    func json() throws {
        var filter = NoteFilter()
        filter.tags = ["a", "b"]
        filter.tagMatch = .any
        filter.spaceId = UUID()
        filter.hasImages = true
        filter.modified = .month
        #expect(NoteFilter(json: filter.json) == filter)
        #expect(NoteFilter().json == "{}")
        #expect(NoteFilter(json: "pas du json").isEmpty)
        var tablesOnly = NoteFilter()
        tablesOnly.hasTables = true
        #expect(NoteFilter(json: #"{"modified":"siècle","futur":1,"hasTables":true}"#) == tablesOnly)
    }
}

@Suite("Tri et groupes de notes")
struct NoteSortTests {
    @Test("Par modification, la plus récente d'abord, et on peut inverser")
    func modified() {
        let old = item("Ancienne", modified: -100)
        let new = item("Récente", modified: 0)
        #expect(NoteSort().sorted([old, new]) == [new, old])
        #expect(NoteSort(key: .modified, ascending: true).sorted([new, old]) == [old, new])
    }

    @Test("Par création")
    func created() {
        let first = item("Première", modified: 0, created: -100)
        let second = item("Seconde", modified: -50, created: 0)
        #expect(NoteSort(key: .created).sorted([first, second]) == [second, first])
    }

    @Test("Par titre, de A à Z sans tenir compte des accents ni de la casse")
    func title() {
        let notes = [item("zèbre"), item("Éléphant"), item("abeille"), item("")]
        #expect(NoteSort(key: .title).sorted(notes).map(\.title) == ["", "abeille", "Éléphant", "zèbre"])
        #expect(NoteSort(key: .title, ascending: false).sorted(notes).map(\.title) == ["zèbre", "Éléphant", "abeille", ""])
    }

    @Test("Les notes à égalité gardent toujours le même ordre")
    func stable() {
        let notes = (0 ..< 20).map { item("Même titre \($0 % 2)") }
        #expect(NoteSort(key: .title).sorted(notes) == NoteSort(key: .title).sorted(notes.reversed()))
    }

    @Test("Les épinglées d'abord, puis des groupes par date")
    func sections() {
        let day: TimeInterval = 86_400
        let pinned = item("Épinglée", modified: -200 * day, pinned: true)
        let today = item("Aujourd'hui", modified: -60)
        let week = item("Semaine", modified: -3 * day)
        let month = item("Mois", modified: -20 * day)
        let older = item("Plus tôt", modified: -90 * day)
        let sections = NoteSort().sections([older, month, week, today, pinned], now: reference, calendar: calendar)
        #expect(sections.map(\.kind).prefix(4) == [.pinned, .today, .lastWeek, .lastMonth])
        #expect(sections[1].items == [today])
        #expect(sections.count == 5)
        if case .month = sections[4].kind {} else if case .year = sections[4].kind {} else { Issue.record("Un mois ou une année attendu") }
    }

    @Test("Par titre, toutes les notes sont dans un seul groupe")
    func titleSection() {
        let sections = NoteSort(key: .title).sections([item("B"), item("A", pinned: true), item("C")])
        #expect(sections.map(\.kind) == [.pinned, .all])
        #expect(sections[1].items.map(\.title) == ["B", "C"])
    }
}

@Suite("Organisation des notes : base de données")
struct NoteOrganizationDatabaseTests {
    @Test("La liste légère donne les étiquettes, les cases, les tableaux et la première image")
    func listItems() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Projet #Alpha")
        let imageId = UUID()
        note.setBlocks([
            NoteBlock(text: "À faire #urgent"),
            NoteBlock(kind: .checkbox, text: "Appeler"),
            NoteBlock.table(rows: 1, columns: 2),
            NoteBlock(kind: .image, attachmentId: imageId),
        ])
        try await services.notes.save(note)
        let noteId = note.id
        try await services.database.writer.write { db in
            try Attachment(id: imageId, noteId: noteId, localFileName: "x.jpg", mimeType: "image/jpeg").insert(db)
        }
        let plain = Note(title: "Simple")
        try await services.notes.save(plain)
        try await services.notes.save(Note())  // vide : absente
        var trashed = Note(title: "Supprimée")
        trashed.deletedAt = .now
        try await services.notes.save(trashed)

        let items = try await services.database.reader.read { db in try NoteListItem.fetchAll(db, sql: NoteListItem.query) }
        #expect(Set(items.map(\.title)) == ["Projet #Alpha", "Simple"])
        let rich = try #require(items.first { $0.id == note.id })
        #expect(Set(rich.tags) == ["alpha", "urgent"])
        #expect(rich.hasChecklist && rich.hasTables && rich.hasImages && rich.hasAttachments)
        #expect(rich.firstImageId == imageId)
        let simple = try #require(items.first { $0.id == plain.id })
        #expect(simple.tags.isEmpty && !simple.hasChecklist && !simple.hasTables && !simple.hasImages && !simple.hasAttachments)
        #expect(TagCount.counts(in: items).map(\.tag).sorted() == ["alpha", "urgent"])
    }

    @Test("Ranger, épingler et supprimer plusieurs notes à la fois")
    func batch() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(name: "Dossier")
        try await services.spaces.save(folder)
        let notes = (1 ... 3).map { Note(title: "Note \($0)") }
        for note in notes { try await services.notes.save(note) }
        let chosen = [notes[0].id, notes[1].id]

        try await services.notes.move(ids: chosen, to: folder.id)
        try await services.notes.setFavorite(true, ids: chosen)
        var items = try await services.database.reader.read { db in try NoteListItem.fetchAll(db, sql: NoteListItem.query) }
        #expect(Set(items.filter { $0.spaceId == folder.id && $0.isFavorite }.map(\.id)) == Set(chosen))

        try await services.notes.trash(ids: chosen)
        items = try await services.database.reader.read { db in try NoteListItem.fetchAll(db, sql: NoteListItem.query) }
        #expect(items.map(\.id) == [notes[2].id])
    }

    @Test("Un dossier s'épingle et se désépingle")
    func pinFolder() async throws {
        let services = try AppServices.inMemory()
        let folder = Space(name: "Dossier")
        try await services.spaces.save(folder)
        try await services.spaces.setPinned(true, id: folder.id)
        #expect(try await services.spaces.space(id: folder.id)?.isPinned == true)
        try await services.spaces.setPinned(false, id: folder.id)
        #expect(try await services.spaces.space(id: folder.id)?.isPinned == false)
    }

    @Test("Un dossier intelligent garde ses critères et disparaît quand on le supprime")
    func smartFolders() async throws {
        let services = try AppServices.inMemory()
        var filter = NoteFilter()
        filter.tags = ["idée"]
        filter.pinnedOnly = true
        let folder = SmartFolder(name: "Idées épinglées", filter: filter)
        try await services.smartFolders.save(folder)
        let stored = try #require(try await services.smartFolders.smartFolder(id: folder.id))
        #expect(stored.name == "Idées épinglées")
        #expect(stored.filter == filter)

        try await services.smartFolders.delete(id: folder.id)
        #expect(try await services.smartFolders.smartFolder(id: folder.id) == nil)
    }

    @Test("Supprimer pour de bon une note de la corbeille, pas une note vivante")
    func permanentDelete() async throws {
        let services = try AppServices.inMemory()
        let alive = Note(title: "Vivante")
        var trashed = Note(title: "Supprimée")
        trashed.deletedAt = .now
        try await services.notes.save(alive)
        try await services.notes.save(trashed)

        let removed = try await services.trash.deleteNotesPermanently(ids: [alive.id, trashed.id])
        #expect(removed == 1)
        #expect(try await services.notes.note(id: alive.id) != nil)
        #expect(try await services.notes.note(id: trashed.id) == nil)
    }

    @Test("Vider la corbeille supprime notes, tâches et dossiers supprimés")
    func emptyAll() async throws {
        let services = try AppServices.inMemory()
        var note = Note(title: "Supprimée")
        note.deletedAt = .now
        var space = Space(name: "Supprimé")
        space.deletedAt = .now
        let alive = Note(title: "Vivante")
        try await services.notes.save(note)
        try await services.notes.save(alive)
        try await services.spaces.save(space)

        #expect(try await services.trash.emptyAll() == 2)
        #expect(try await services.notes.note(id: note.id) == nil)
        #expect(try await services.notes.note(id: alive.id) != nil)
        #expect(try await services.spaces.space(id: space.id) == nil)
    }
}

@Suite("Arbre des dossiers et rangements croisés (D147)")
struct SpaceTreeCycleTests {
    @Test("Deux dossiers rangés l'un dans l'autre restent visibles")
    func crossedParentsStayVisible() {
        let first = UUID(), second = UUID()
        let tree = SpaceTree(spaces: [Space(id: first, name: "A", parentId: second), Space(id: second, name: "B", parentId: first)])
        #expect(Set(tree.flattened.map(\.space.id)) == [first, second])
    }

    @Test("Un troisième niveau remonte à la racine au lieu de disparaître")
    func thirdLevelComesBackToRoot() {
        let root = UUID(), middle = UUID(), deep = UUID()
        let tree = SpaceTree(spaces: [
            Space(id: root, name: "Racine"), Space(id: middle, name: "Milieu", parentId: root),
            Space(id: deep, name: "Profond", parentId: middle),
        ])
        #expect(Set(tree.flattened.map(\.space.id)) == [root, middle, deep])
        #expect(tree.roots.contains { $0.id == deep })
    }
}
