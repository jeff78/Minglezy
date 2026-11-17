import Foundation
import Testing

@testable import MinglezyCore

private let calendar: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    return calendar
}()

private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
    calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour)) ?? .now
}

@Suite("Prochaine échéance d'une tâche récurrente")
struct RecurrenceRuleTests {
    private func rolled(
        _ recurrence: Recurrence?,
        due: Date?,
        reminder: Date? = nil,
        now: Date
    ) -> TaskItem? {
        TaskItem(title: "Arroser", dueAt: due, reminderAt: reminder, recurrence: recurrence)
            .rolledForward(now: now, calendar: calendar)
    }

    @Test("Une tâche quotidienne du jour revient demain")
    func dailyDueToday() {
        let next = rolled(.daily, due: date(2026, 11, 5), now: date(2026, 11, 5, hour: 15))
        #expect(next?.dueAt == date(2026, 11, 6))
        #expect(next?.status == .todo)
        #expect(next?.completedAt == nil)
    }

    @Test("Une tâche en retard revient après aujourd'hui, pas dans le passé")
    func overdueSkipsMissedOccurrences() {
        #expect(rolled(.daily, due: date(2026, 11, 1), now: date(2026, 11, 5, hour: 15))?.dueAt == date(2026, 11, 6))
        // Les jeudis après le 1er octobre : 8, 15, 22 et 29 octobre, 5 novembre (aujourd'hui, donc écarté), puis le 12.
        #expect(rolled(.weekly, due: date(2026, 10, 1), now: date(2026, 11, 5, hour: 15))?.dueAt == date(2026, 11, 12))
    }

    @Test("Terminer en avance saute l'échéance prévue")
    func completingEarlyMovesToTheFollowingOccurrence() {
        #expect(rolled(.weekly, due: date(2026, 11, 12), now: date(2026, 11, 5))?.dueAt == date(2026, 11, 19))
    }

    @Test("Chaque rythme avance d'une période")
    func eachRhythm() {
        let now = date(2026, 11, 5)
        #expect(rolled(.weekly, due: date(2026, 11, 5), now: now)?.dueAt == date(2026, 11, 12))
        #expect(rolled(.monthly, due: date(2026, 11, 5), now: now)?.dueAt == date(2026, 12, 5))
        #expect(rolled(.yearly, due: date(2026, 11, 5), now: now)?.dueAt == date(2027, 11, 5))
    }

    @Test("Un 31 du mois ne glisse pas : chaque échéance se calcule depuis l'origine")
    func monthEndDoesNotDrift() {
        #expect(rolled(.monthly, due: date(2026, 1, 31), now: date(2026, 1, 31))?.dueAt == date(2026, 2, 28))
        // Du 31 janvier, en retard au 15 mars : février est trop tôt, mars a bien un 31.
        #expect(rolled(.monthly, due: date(2026, 1, 31), now: date(2026, 3, 15))?.dueAt == date(2026, 3, 31))
    }

    @Test("Le rappel avance du même nombre de périodes, à la même heure")
    func reminderFollowsTheDueDate() {
        let next = rolled(.daily, due: date(2026, 11, 1), reminder: date(2026, 10, 31, hour: 18), now: date(2026, 11, 5))
        #expect(next?.dueAt == date(2026, 11, 6))
        // Cinq périodes plus tard : de la veille de l'échéance à la veille de la nouvelle échéance, toujours à 18 h.
        #expect(next?.reminderAt == date(2026, 11, 5, hour: 18))
        #expect(rolled(.daily, due: date(2026, 11, 5), now: date(2026, 11, 5))?.reminderAt == nil)
    }

    @Test("Sans rythme ou sans échéance, la tâche se termine comme une autre")
    func nothingToRoll() {
        #expect(rolled(nil, due: date(2026, 11, 5), now: date(2026, 11, 5)) == nil)
        #expect(rolled(.daily, due: nil, now: date(2026, 11, 5)) == nil)
    }
}

@Suite("Terminer une tâche récurrente")
struct RecurrenceCompletionTests {
    @Test("Elle reste à faire, avance à sa prochaine échéance et reprogramme son rappel")
    func completingRollsTheTask() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let task = TaskItem(
            title: "Prendre le médicament",
            dueAt: date(2026, 11, 5),
            reminderAt: date(2026, 11, 5, hour: 8),
            recurrence: .daily
        )
        try await services.tasks.save(task)

        try await services.tasks.setDone(true, id: task.id, now: date(2026, 11, 5, hour: 9), calendar: calendar)

        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.status == .todo)
        #expect(stored.completedAt == nil)
        #expect(stored.dueAt == date(2026, 11, 6))
        #expect(stored.reminderAt == date(2026, 11, 6, hour: 8))
        #expect(stored.recurrence == .daily)
        #expect(spy.calls.last?.reminderAt == date(2026, 11, 6, hour: 8), "La notification suit la nouvelle date")

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.open.map(\.title) == ["Prendre le médicament"])
        #expect(lists.done.map(\.title) == ["Prendre le médicament"], "La fois faite est gardée dans les terminées (D178)")
    }

    @Test("La fois faite est une tâche terminée ordinaire, sans rythme, sans rappel et sans note d'origine")
    func finishedOccurrenceIsAPlainDoneTask() async throws {
        let spy = SpyScheduler()
        let services = try AppServices.inMemory(reminders: spy)
        let space = Space(name: "Maison")
        try await services.spaces.save(space)
        let noteId = UUID()
        let task = TaskItem(
            title: "Arroser",
            details: "Les plantes du salon",
            dueAt: date(2026, 11, 5),
            reminderAt: date(2026, 11, 5, hour: 8),
            priority: .high,
            spaceId: space.id,
            sourceNoteId: noteId,
            recurrence: .daily,
            checklist: [ChecklistItem(title: "Salon", isDone: true), ChecklistItem(title: "Bureau")],
            extraReminders: [date(2026, 11, 5, hour: 7)]
        )
        try await services.tasks.save(task)
        let doneAt = date(2026, 11, 5, hour: 9)

        try await services.tasks.setDone(true, id: task.id, now: doneAt, calendar: calendar)

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        let copy = try #require(lists.done.first)
        #expect(copy.id != task.id)
        #expect(copy.title == "Arroser")
        #expect(copy.details == "Les plantes du salon")
        #expect(copy.dueAt == date(2026, 11, 5), "L'échéance de cette fois, pas de la suivante")
        #expect(copy.completedAt == doneAt)
        #expect(copy.priority == .high)
        #expect(copy.spaceId == space.id)
        #expect(copy.checklist.map(\.isDone) == [true, false], "La liste telle qu'elle était cochée")
        #expect(copy.recurrence == nil)
        #expect(copy.reminderAt == nil)
        #expect(copy.extraReminders.isEmpty)
        #expect(copy.sourceNoteId == nil)

        let series = try #require(try await services.tasks.task(id: task.id))
        #expect(series.checklist.allSatisfy { !$0.isDone }, "La série repart d'une liste à refaire")
        #expect(lists.open.map(\.id) == [task.id])
    }

    @Test("Chaque fois faite ajoute une copie, et rouvrir une copie ne fait pas reculer la série")
    func everyOccurrenceAddsACopy() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Courir", dueAt: date(2026, 11, 5), recurrence: .daily)
        try await services.tasks.save(task)

        try await services.tasks.setDone(true, id: task.id, now: date(2026, 11, 5, hour: 9), calendar: calendar)
        try await services.tasks.setDone(true, id: task.id, now: date(2026, 11, 6, hour: 9), calendar: calendar)

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.done.map(\.dueAt) == [date(2026, 11, 6), date(2026, 11, 5)], "La plus récente d'abord")
        #expect(lists.open.first?.dueAt == date(2026, 11, 7))

        let copy = try #require(lists.done.first)
        try await services.tasks.setDone(false, id: copy.id)
        #expect(try await services.tasks.task(id: task.id)?.dueAt == date(2026, 11, 7))
    }

    @Test("La dernière fois d'une série qui finit se termine sans copie en plus")
    func lastOccurrenceMakesNoExtraCopy() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(
            title: "Dernière", dueAt: date(2026, 11, 9), recurrence: .weekly,
            recurrenceRule: RecurrenceRule(end: .afterCount(1)))
        try await services.tasks.save(task)

        try await services.tasks.setDone(true, id: task.id, now: date(2026, 11, 9, hour: 9), calendar: calendar)

        var iterator = services.tasks.observeLists().makeAsyncIterator()
        let lists = try #require(try await iterator.next())
        #expect(lists.done.map(\.id) == [task.id])
        #expect(lists.open.isEmpty)
    }

    @Test("Une tâche sans échéance qui garde un rythme se termine normalement")
    func recurringWithoutDueDateCompletes() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Orpheline", recurrence: .weekly)
        try await services.tasks.save(task)
        try await services.tasks.setDone(true, id: task.id)
        #expect(try await services.tasks.task(id: task.id)?.status == .done)
    }

    @Test("Une tâche ordinaire se termine comme avant")
    func ordinaryTaskStillCompletes() async throws {
        let services = try AppServices.inMemory()
        let task = TaskItem(title: "Une fois", dueAt: date(2026, 11, 5))
        try await services.tasks.save(task)
        try await services.tasks.setDone(true, id: task.id, now: date(2026, 11, 5, hour: 9), calendar: calendar)
        let stored = try #require(try await services.tasks.task(id: task.id))
        #expect(stored.status == .done)
        #expect(stored.dueAt == date(2026, 11, 5))
    }

    @Test("Le rythme est modifiable depuis l'écran sans être défait par un changement venu d'ailleurs")
    func recurrenceFollowsTheEditedFieldRule() async throws {
        let services = try AppServices.inMemory()
        let known = TaskItem(title: "Arroser", dueAt: date(2026, 11, 5), recurrence: .weekly)
        try await services.tasks.save(known)

        var remote = known
        remote.recurrence = .monthly
        remote.updatedAt = known.updatedAt.addingTimeInterval(60)
        try await services.tasks.save(remote)

        // L'écran n'a pas touché au rythme : il prend celui de la base.
        var edited = known
        edited.title = "Arroser le jardin"
        let saved = try await services.tasks.saveEdited(edited, basedOn: known)
        #expect(saved.recurrence == .monthly)
        #expect(saved.title == "Arroser le jardin")
    }
}

@Suite("Export du rythme")
struct RecurrenceExportTests {
    @Test("Le rythme d'une tâche récurrente est exporté en Markdown et en CSV")
    func recurrenceIsExported() {
        let weekly = TaskItem(title: "Arroser", dueAt: date(2026, 11, 5), recurrence: .weekly)
        let plain = TaskItem(title: "Une fois")

        let markdown = TaskExport.markdown([weekly, plain]) { _ in nil }
        #expect(markdown.contains("se répète chaque semaine"))
        #expect(markdown.components(separatedBy: "se répète").count == 2, "Seule la tâche récurrente en parle")

        let csv = TaskExport.csv([weekly, plain], locale: Locale(identifier: "en_US"), spaceName: { _ in nil }, noteTitle: { _ in nil })
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines[1].contains(",hebdomadaire,"), "La colonne de répétition")
        #expect(lines[2].contains(",non,,"), "Une tâche simple a une répétition vide")
    }
}
