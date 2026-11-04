import Foundation
import GRDB
import Testing

@testable import MinglezyCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)
private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    return calendar
}()

private func note(_ title: String, blocks: [NoteBlock] = [NoteBlock(text: "Texte")], spaceId: UUID? = nil) -> Note {
    var note = Note(title: title, spaceId: spaceId, now: now)
    note.setBlocks(blocks)
    return note
}

private func context(spaces: [Space] = [], recent: UUID? = nil, hasTasks: Bool = false) -> SuggestionContext {
    SuggestionContext(spaces: SpaceTree(spaces: spaces), recentSpaceId: recent, hasTasksFromNote: hasTasks, now: now, calendar: calendar)
}

@Suite("Suggestions par règles")
struct RuleBasedSuggestionTests {
    private let provider = RuleBasedSuggestionProvider()

    @Test("Des cases à cocher proposent de créer des tâches")
    func checkboxes() async {
        let note = note(
            "Courses",
            blocks: [
                NoteBlock(kind: .checkbox, text: "Pain"),
                NoteBlock(kind: .checkbox, text: "Lait", isChecked: true),
                NoteBlock(kind: .checkbox, text: "  "),
                NoteBlock(kind: .checkbox, text: "Beurre"),
            ]
        )
        let suggestion = await provider.suggestion(for: note, context: context())
        #expect(suggestion?.kind == .createTasks(titles: ["Pain", "Beurre"]))
    }

    @Test("Des cases toutes cochées ne proposent rien")
    func checkedBoxesOnly() async {
        let note = note("Fait", blocks: [NoteBlock(kind: .checkbox, text: "Pain", isChecked: true)])
        #expect(await provider.suggestion(for: note, context: context()) == nil)
    }

    @Test("Une date à venir dans le texte propose une tâche avec échéance")
    func dueDate() async throws {
        let note = note("Dentiste", blocks: [NoteBlock(text: "Rendez-vous le 2030-05-14 à 10h")])
        let suggestion = try #require(await provider.suggestion(for: note, context: context()))
        guard case .createTask(let title, let date) = suggestion.kind else {
            Issue.record("Une tâche avec échéance était attendue")
            return
        }
        #expect(title == "Dentiste")
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        #expect(parts.year == 2030 && parts.month == 5 && parts.day == 14)
    }

    @Test("Une date passée n'est pas proposée")
    func pastDate() async {
        let note = note("Archive", blocks: [NoteBlock(text: "C'était le 2001-03-02")])
        #expect(await provider.suggestion(for: note, context: context()) == nil)
    }

    @Test("Un mois ou un jour sans chiffre n'est pas une échéance")
    func wordsWithoutDigits() async {
        let note = note("Idées", blocks: [NoteBlock(text: "Peut-être en mai ou un dimanche")])
        #expect(await provider.suggestion(for: note, context: context()) == nil)
    }

    @Test("Une tâche déjà créée depuis la note évite de la reproposer")
    func alreadyConverted() async {
        let note = note("Courses", blocks: [NoteBlock(kind: .checkbox, text: "Pain")])
        #expect(await provider.suggestion(for: note, context: context(hasTasks: true)) == nil)
    }

    @Test("Un mot du titre qui correspond à un dossier propose de ranger la note dedans")
    func titleKeyword() async {
        let home = Space(kind: .folder, name: "Maison", now: now)
        let work = Space(kind: .folder, name: "Travail", now: now)
        let suggestion = await provider.suggestion(for: note("Peinture de la maison"), context: context(spaces: [home, work]))
        #expect(suggestion?.kind == .moveToSpace(id: home.id, name: "Maison"))
    }

    @Test("La correspondance ignore accents, casse et pluriel")
    func keywordIsForgiving() async {
        let space = Space(kind: .project, name: "Réunions", now: now)
        let suggestion = await provider.suggestion(for: note("compte rendu REUNION du lundi"), context: context(spaces: [space]))
        #expect(suggestion?.kind == .moveToSpace(id: space.id, name: "Réunions"))
    }

    @Test("Le dossier utilisé le plus récemment est proposé à défaut de mot correspondant")
    func recentSpace() async {
        let space = Space(kind: .folder, name: "Idées", now: now)
        let suggestion = await provider.suggestion(for: note("Quelque chose"), context: context(spaces: [space], recent: space.id))
        #expect(suggestion?.kind == .moveToSpace(id: space.id, name: "Idées"))
    }

    @Test("Une note déjà rangée n'est pas proposée au rangement")
    func alreadyFiled() async {
        let space = Space(kind: .folder, name: "Maison", now: now)
        let note = note("Maison", spaceId: space.id)
        #expect(await provider.suggestion(for: note, context: context(spaces: [space], recent: space.id)) == nil)
    }

    @Test("Un projet terminé n'est jamais proposé")
    func doneProject() async {
        let done = Space(kind: .project, name: "Maison", status: .done, now: now)
        #expect(await provider.suggestion(for: note("Maison"), context: context(spaces: [done], recent: done.id)) == nil)
    }

    @Test("Une seule suggestion à la fois, la date passe avant les cases et le rangement")
    func oneAtATimeInOrder() async throws {
        let space = Space(kind: .folder, name: "Maison", now: now)
        let note = note(
            "Maison",
            blocks: [NoteBlock(text: "Plombier le 2030-01-20"), NoteBlock(kind: .checkbox, text: "Appeler")]
        )
        let first = try #require(await provider.suggestion(for: note, context: context(spaces: [space])))
        #expect(first.family == "date")
    }

    @Test("Une note sans rien de particulier ne reçoit aucune suggestion")
    func nothingToSuggest() async {
        #expect(await provider.suggestion(for: note("Pensée du jour"), context: context()) == nil)
    }
}

@Suite("Service de suggestions")
struct SuggestionServiceTests {
    private func makeServices() throws -> (AppServices, SuggestionService) {
        let services = try AppServices.inMemory()
        let defaults = UserDefaults(suiteName: UUID().uuidString) ?? .standard
        let service = SuggestionService(
            database: services.database,
            notes: services.notes,
            tasks: services.tasks,
            ignored: IgnoredSuggestions(defaults: defaults)
        )
        return (services, service)
    }

    @Test("Le dossier d'une autre note modifiée cette semaine est proposé")
    func recentSpaceFromData() async throws {
        let (services, service) = try makeServices()
        let space = Space(kind: .folder, name: "Perso", now: .now)
        try await services.spaces.save(space)
        var filed = note("Déjà rangée", spaceId: space.id)
        filed.updatedAt = .now
        try await services.notes.save(filed)
        let fresh = note("Nouvelle idée")
        try await services.notes.save(fresh)

        let suggestion = await service.suggestion(forNote: fresh.id)
        #expect(suggestion?.kind == .moveToSpace(id: space.id, name: "Perso"))
    }

    @Test("Un dossier utilisé il y a plus d'une semaine n'est pas proposé")
    func oldSpaceIsNotRecent() async throws {
        let (services, service) = try makeServices()
        let space = Space(kind: .folder, name: "Perso", now: .now)
        try await services.spaces.save(space)
        var filed = note("Déjà rangée", spaceId: space.id)
        filed.updatedAt = .now.addingTimeInterval(-10 * 86_400)
        try await services.notes.save(filed)
        let fresh = note("Nouvelle idée")
        try await services.notes.save(fresh)

        #expect(await service.suggestion(forNote: fresh.id) == nil)
    }

    @Test("Une note vide ou supprimée n'a pas de suggestion")
    func blankOrDeleted() async throws {
        let (services, service) = try makeServices()
        let blank = Note(now: now)
        try await services.notes.save(blank)
        #expect(await service.suggestion(forNote: blank.id) == nil)

        let todo = note("À faire", blocks: [NoteBlock(kind: .checkbox, text: "Appeler")])
        try await services.notes.save(todo)
        try await services.notes.trash(id: todo.id)
        #expect(await service.suggestion(forNote: todo.id) == nil)
    }

    @Test("Ignorer une suggestion la fait disparaître pour cette note")
    func ignoring() async throws {
        let (services, service) = try makeServices()
        let todo = note("Courses", blocks: [NoteBlock(kind: .checkbox, text: "Pain")])
        try await services.notes.save(todo)

        let suggestion = try #require(await service.suggestion(forNote: todo.id))
        service.ignore(suggestion)
        #expect(await service.suggestion(forNote: todo.id) == nil)
    }

    @Test("Accepter des cases à cocher crée une tâche par case, reliée à la note et rangée avec elle")
    func acceptTasks() async throws {
        let (services, service) = try makeServices()
        let space = Space(kind: .folder, name: "Maison", now: .now)
        try await services.spaces.save(space)
        let todo = note(
            "Courses",
            blocks: [NoteBlock(kind: .checkbox, text: "Pain"), NoteBlock(kind: .checkbox, text: "Lait")],
            spaceId: space.id
        )
        try await services.notes.save(todo)

        let suggestion = try #require(await service.suggestion(forNote: todo.id))
        try await service.accept(suggestion)

        let tasks = try await services.database.reader.read { try TaskItem.order(Column("title")).fetchAll($0) }
        #expect(tasks.map(\.title) == ["Lait", "Pain"])
        #expect(tasks.allSatisfy { $0.sourceNoteId == todo.id && $0.spaceId == space.id })
        // La note est conservée, et la suggestion ne revient pas.
        #expect(try await services.notes.note(id: todo.id) != nil)
        #expect(await service.suggestion(forNote: todo.id) == nil)
    }

    @Test("Accepter une date crée une tâche avec cette échéance")
    func acceptDueDate() async throws {
        let (services, service) = try makeServices()
        let dentist = note("Dentiste", blocks: [NoteBlock(text: "Rendez-vous le 2031-02-18")])
        try await services.notes.save(dentist)

        let suggestion = try #require(await service.suggestion(forNote: dentist.id))
        try await service.accept(suggestion)

        let task = try #require(try await services.database.reader.read { try TaskItem.fetchOne($0) })
        #expect(task.title == "Dentiste")
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: try #require(task.dueAt))
        #expect(parts.year == 2031 && parts.month == 2 && parts.day == 18)
    }

    @Test("Accepter un rangement déplace la note")
    func acceptMove() async throws {
        let (services, service) = try makeServices()
        let home = Space(kind: .folder, name: "Maison", now: .now)
        try await services.spaces.save(home)
        let peinture = note("Peinture de la maison")
        try await services.notes.save(peinture)

        let suggestion = try #require(await service.suggestion(forNote: peinture.id))
        try await service.accept(suggestion)
        #expect(try await services.notes.note(id: peinture.id)?.spaceId == home.id)
    }
}

@Suite("Modèles de départ")
struct StarterTemplateTests {
    @Test("Chaque modèle crée quelques dossiers et une note d'exemple, sauf l'espace vide")
    func plans() {
        for template in StarterTemplate.allCases where template != .empty {
            let plan = template.plan
            #expect(plan.folders.count + plan.projects.count >= 2 && plan.folders.count + plan.projects.count <= 4)
            #expect(plan.exampleNote != nil)
        }
        #expect(StarterTemplate.empty.plan.folders.isEmpty)
        #expect(StarterTemplate.empty.plan.exampleNote == nil)
    }

    @Test("Installer un modèle crée ses espaces et sa note, lisibles ensuite")
    func install() async throws {
        let services = try AppServices.inMemory()
        let result = try await services.spaces.install(.projects)

        #expect(result.spaces.map(\.name).sorted() == ["Clients", "Idées", "Mon premier projet"])
        #expect(result.spaces.filter { $0.kind == .project }.count == 1)
        let note = try #require(result.note)
        #expect(!note.isBlank)
        #expect(note.blockList.contains { $0.kind == .checkbox })
        let stored = try await services.notes.note(id: note.id)
        #expect(stored?.title == "Bienvenue dans Minglezy")
    }

    @Test("L'espace vide ne crée rien")
    func installEmpty() async throws {
        let services = try AppServices.inMemory()
        let result = try await services.spaces.install(.empty)
        #expect(result.spaces.isEmpty)
        #expect(result.note == nil)
        let count = try await services.database.reader.read { try Space.fetchCount($0) + Note.fetchCount($0) }
        #expect(count == 0)
    }

    @Test("La note d'exemple est trouvable par la recherche")
    func exampleIsSearchable() async throws {
        let services = try AppServices.inMemory()
        try await services.spaces.install(.studies)
        #expect(try await services.search.search("bienvenue").count == 1)
    }
}
