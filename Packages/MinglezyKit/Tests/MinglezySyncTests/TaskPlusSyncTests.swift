import CloudKit
import Foundation
import Testing

@testable import MinglezyCore
@testable import MinglezySync

/// Les rappels en plus, l'heure des tâches et les listes intelligentes de tâches voyagent entre appareils (décision D128).
@Suite("Synchronisation : rappels, heure et listes intelligentes de tâches")
struct TaskPlusSyncTests {
    private func roundTrip(_ record: SyncRecord) throws -> SyncRecord {
        let cloud = CloudKitMapping.record(from: record)
        return try #require(CloudKitMapping.syncRecord(from: cloud))
    }

    @Test("Les rappels en plus et le bloc de temps font l'aller-retour avec CloudKit")
    func taskRoundTrip() throws {
        var task = TaskItem(title: "Réunion", dueAt: moment(86_400), reminderAt: moment(90_000))
        task.extraReminders = [moment(80_000), moment(85_000)]
        task.startMinute = 14 * 60 + 30
        task.durationMinutes = 90
        let record = SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task))

        let back = SyncCodec.task(id: task.id, fields: try roundTrip(record).fields)
        #expect(back.extraReminders == task.extraReminders)
        #expect(back.startMinute == 870)
        #expect(back.durationMinutes == 90)
    }

    @Test("Une répétition personnalisée fait l'aller-retour avec CloudKit (D145)")
    func customRecurrenceRoundTrip() throws {
        let rule = RecurrenceRule(interval: 2, weekdays: [2, 5], end: .afterCount(6))
        let task = TaskItem(title: "Sport", dueAt: moment(86_400), recurrence: .weekly, recurrenceRule: rule)
        let record = SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task))

        let back = SyncCodec.task(id: task.id, fields: try roundTrip(record).fields)
        #expect(back.recurrence == .weekly)
        #expect(back.recurrenceRule == rule)
    }

    @Test("Une répétition simple n'écrit pas de règle, et une règle sans rythme est ignorée")
    func recurrenceRuleNeedsARhythm() {
        let simple = TaskItem(title: "Arroser", dueAt: moment(86_400), recurrence: .weekly)
        #expect(SyncCodec.fields(of: simple)["recurrenceRule"] == nil)

        // Une version plus ancienne a retiré le rythme sans connaître la règle : la tâche ne se répète plus.
        var fields = SyncCodec.fields(of: TaskItem(title: "Arroser", recurrence: .weekly, recurrenceRule: RecurrenceRule(interval: 2)))
        fields["recurrence"] = nil
        #expect(SyncCodec.task(id: UUID(), fields: fields).recurrenceRule == nil)
    }

    @Test("Une tâche sans rappel en plus ni heure n'écrit aucun de ces champs")
    func plainTaskHasNoNewFields() {
        let fields = SyncCodec.fields(of: TaskItem(title: "Simple"))
        #expect(fields["extraReminders"] == nil)
        #expect(fields["startMinute"] == nil)
        #expect(fields["durationMinutes"] == nil)
    }

    @Test("Une liste intelligente de tâches fait l'aller-retour avec CloudKit")
    func smartTaskListRoundTrip() throws {
        var filter = TaskFilter()
        filter.priorities = [.high]
        filter.due = .week
        let list = SmartTaskList(name: "Urgences de la semaine", filter: filter, sortOrder: 2)
        let record = SyncRecord(key: RecordKey(.smartTaskList, list.id), fields: SyncCodec.fields(of: list))

        let back = SyncCodec.smartTaskList(id: list.id, fields: try roundTrip(record).fields)
        #expect(back.name == list.name)
        #expect(back.filter == filter)
        #expect(back.sortOrder == 2)
    }

    @Test("Le nom et les critères d'une liste intelligente sont chiffrés de bout en bout")
    func smartTaskListIsEncrypted() {
        #expect(SyncKind.smartTaskList.encryptedFields == ["name", "rules"])
        #expect(SyncKind(recordType: "SmartTaskList") == .smartTaskList)
    }

    @Test("Un rappel est à chacun : celui d'une tâche partagée ne va pas chez le propriétaire")
    func remindersArePersonal() {
        let fields = SyncStore.personalFields(.task, structural: false)
        #expect(fields.contains("reminderAt"))
        #expect(fields.contains("extraReminders"))
    }

    @Test("Les rappels en plus et l'heure d'une tâche arrivent sur l'autre appareil")
    func taskTravels() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let tablet = try FakeDevice("iPad")
        var task = TaskItem(title: "Réunion", dueAt: moment(86_400), reminderAt: moment(90_000), now: moment(0))
        task.extraReminders = [moment(80_000)]
        task.startMinute = 600
        task.durationMinutes = 45
        try await phone.services.tasks.save(task)

        try await phone.sync(with: cloud)
        try await tablet.sync(with: cloud)

        let received = try #require(try await tablet.task(task.id))
        #expect(received.extraReminders == [moment(80_000)])
        #expect(received.startMinute == 600)
        #expect(received.durationMinutes == 45)
    }

    @Test("Une liste intelligente de tâches créée sur un appareil arrive sur l'autre, et sa suppression aussi")
    func smartTaskListTravels() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let tablet = try FakeDevice("iPad")
        var filter = TaskFilter()
        filter.recurringOnly = true
        let list = SmartTaskList(name: "Qui se répètent", filter: filter, now: moment(0))
        try await phone.services.smartTaskLists.save(list, now: moment(1))

        try await phone.sync(with: cloud)
        try await tablet.sync(with: cloud)
        let received = try #require(try await tablet.services.smartTaskLists.smartTaskList(id: list.id))
        #expect(received.name == "Qui se répètent")
        #expect(received.filter == filter)

        try await tablet.services.smartTaskLists.delete(id: list.id, now: moment(10))
        try await tablet.sync(with: cloud)
        try await phone.sync(with: cloud)
        #expect(try await phone.services.smartTaskLists.smartTaskList(id: list.id) == nil)
    }
}
