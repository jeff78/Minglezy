import CloudKit
import Foundation
import Testing

@testable import MinglezyCore
@testable import MinglezySync

@Suite("Correspondance avec CloudKit")
struct CloudKitMappingTests {
    private func roundTrip(_ record: SyncRecord) throws -> SyncRecord {
        let cloud = CloudKitMapping.record(from: record)
        return try #require(CloudKitMapping.syncRecord(from: cloud))
    }

    @Test("Une note fait l'aller-retour sans perte")
    func noteRoundTrip() throws {
        var note = Note(title: "Courses", spaceId: UUID(), isFavorite: true)
        note.setBlocks([NoteBlock(kind: .checkbox, text: "Pain", isChecked: true)])
        note.deletedAt = moment(5)
        let record = SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note))

        #expect(try roundTrip(record).fields == record.fields)
    }

    @Test("Un dossier épinglé et un dossier intelligent font l'aller-retour sans perte")
    func pinnedAndSmartFolderRoundTrip() throws {
        let space = Space(name: "Travail", sortOrder: 2, color: "blue", isPinned: true)
        let spaceRecord = SyncRecord(key: RecordKey(.space, space.id), fields: SyncCodec.fields(of: space))
        #expect(try roundTrip(spaceRecord).fields == spaceRecord.fields)
        #expect(SyncCodec.space(id: space.id, fields: try roundTrip(spaceRecord).fields).isPinned)

        var filter = NoteFilter()
        filter.tags = ["idée"]
        filter.hasImages = true
        let folder = SmartFolder(name: "Idées en images", filter: filter, sortOrder: 1)
        let record = SyncRecord(key: RecordKey(.smartFolder, folder.id), fields: SyncCodec.fields(of: folder))
        let back = SyncCodec.smartFolder(id: folder.id, fields: try roundTrip(record).fields)
        #expect(back.name == folder.name)
        #expect(back.filter == filter)
        #expect(back.sortOrder == 1)
    }

    @Test("Une tâche complète fait l'aller-retour sans perte")
    func taskRoundTrip() throws {
        var task = TaskItem(
            title: "Appeler",
            details: "Le dentiste",
            dueAt: moment(86_400),
            reminderAt: moment(90_000),
            priority: .high,
            spaceId: UUID(),
            sourceNoteId: UUID(),
            isFavorite: true,
            recurrence: .weekly
        )
        task.status = .done
        task.completedAt = moment(10)
        let record = SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task))

        #expect(try roundTrip(record).fields == record.fields)
    }

    @Test("Un espace et une pièce jointe font l'aller-retour sans perte")
    func spaceAndAttachmentRoundTrip() throws {
        let space = Space(name: "Voyage", parentId: UUID(), sortOrder: 2.5, color: "bleu")
        let spaceRecord = SyncRecord(key: RecordKey(.space, space.id), fields: SyncCodec.fields(of: space))
        #expect(try roundTrip(spaceRecord).fields == spaceRecord.fields)

        let attachment = Attachment(noteId: UUID(), localFileName: "x.jpg", mimeType: "image/jpeg", width: 800, height: 600)
        let attachmentRecord = SyncRecord(key: RecordKey(.attachment, attachment.id), fields: SyncCodec.fields(of: attachment))
        #expect(try roundTrip(attachmentRecord).fields == attachmentRecord.fields)
    }

    @Test("Un espace venu d'une ancienne version, avec un type et un statut, se lit comme un simple dossier")
    func legacySpace() throws {
        let space = Space(name: "Voyage")
        var fields = SyncCodec.fields(of: space)
        fields["kind"] = .text("project")
        fields["status"] = .text("done")
        let record = SyncRecord(key: RecordKey(.space, space.id), fields: fields)

        let back = try roundTrip(record)
        #expect(back.fields["kind"] == nil)
        #expect(back.fields["status"] == nil)
        #expect(SyncCodec.space(id: space.id, fields: back.fields).name == "Voyage")
    }

    @Test("Un rythme inconnu, venu d'une version plus récente, est lu comme une tâche qui ne se répète pas")
    func unknownRecurrenceIsIgnored() {
        var fields = SyncCodec.fields(of: TaskItem(title: "Appeler", dueAt: moment(86_400), recurrence: .daily))
        #expect(SyncCodec.task(id: UUID(), fields: fields).recurrence == .daily)
        fields["recurrence"] = .text("tous-les-deux-jours")
        #expect(SyncCodec.task(id: UUID(), fields: fields).recurrence == nil)
    }

    @Test("La liste d'éléments d'une tâche fait l'aller-retour, et une liste vide n'est pas envoyée")
    func checklistRoundTrip() throws {
        let items = [ChecklistItem(title: "Lait"), ChecklistItem(title: "Pain", isDone: true)]
        let task = TaskItem(title: "Courses", checklist: items)
        let back = try roundTrip(SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task)))
        #expect(SyncCodec.task(id: task.id, fields: back.fields).checklist == items)

        let empty = TaskItem(title: "Seule")
        #expect(SyncCodec.fields(of: empty)["checklist"] == nil)
        #expect(SyncCodec.task(id: empty.id, fields: SyncCodec.fields(of: empty)).checklist == [])
    }

    @Test("Les champs absents restent absents")
    func missingFieldsStayMissing() throws {
        let task = TaskItem(title: "Seul")
        let record = SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task))
        let back = try roundTrip(record)
        #expect(back.fields["recurrence"] == nil)
        #expect(back.fields["dueAt"] == nil)
        #expect(back.fields["spaceId"] == nil)
    }

    @Test("Le texte de l'utilisateur est chiffré, pas lisible dans les champs ordinaires")
    func userTextIsEncrypted() {
        let note = Note(title: "Secret", blocks: #"[{"text":"confidentiel"}]"#)
        let cloud = CloudKitMapping.record(from: SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note)))

        #expect(cloud["title"] == nil)
        #expect(cloud["blocks"] == nil)
        #expect(cloud.encryptedValues["title"] as? String == "Secret")
        #expect(cloud.encryptedValues["blocks"] as? String == #"[{"text":"confidentiel"}]"#)
        // Le reste (dates, favori) sert à l'organisation côté serveur et n'est pas du texte privé.
        #expect(cloud["isFavorite"] != nil)
    }

    @Test("L'enregistrement CloudKit porte le bon type et le bon nom dans la bonne zone")
    func recordIdentity() {
        let id = UUID()
        let cloud = CloudKitMapping.record(
            from: SyncRecord(key: RecordKey(.space, id), fields: SyncCodec.fields(of: Space(id: id, name: "A")))
        )
        #expect(cloud.recordType == "Space")
        #expect(cloud.recordID.recordName == id.uuidString)
        #expect(cloud.recordID.zoneID == CloudKitMapping.zoneID)
    }

    @Test("Les métadonnées du serveur sont gardées puis reprises pour l'envoi suivant")
    func systemFieldsSurvive() throws {
        let task = TaskItem(title: "Appeler")
        let key = RecordKey(.task, task.id)
        let first = CloudKitMapping.record(from: SyncRecord(key: key, fields: SyncCodec.fields(of: task)))

        let archived = CloudKitMapping.archiveSystemFields(of: first)
        let second = CloudKitMapping.record(from: SyncRecord(key: key, fields: SyncCodec.fields(of: task), systemFields: archived))
        #expect(second.recordID == first.recordID)
        #expect(second.recordType == first.recordType)
    }

    @Test("Des métadonnées d'un autre élément sont ignorées")
    func foreignSystemFieldsAreIgnored() {
        let other = TaskItem(title: "Autre")
        let otherRecord = CloudKitMapping.record(
            from: SyncRecord(key: RecordKey(.task, other.id), fields: SyncCodec.fields(of: other))
        )
        let archived = CloudKitMapping.archiveSystemFields(of: otherRecord)

        let task = TaskItem(title: "Appeler")
        let record = CloudKitMapping.record(
            from: SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task), systemFields: archived)
        )
        #expect(record.recordID.recordName == task.id.uuidString)
    }

    @Test("Un type d'enregistrement inconnu est ignoré")
    func unknownRecordType() {
        let cloud = CKRecord(recordType: "Inconnu", recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: CloudKitMapping.zoneID))
        #expect(CloudKitMapping.syncRecord(from: cloud) == nil)
    }

    // MARK: - Erreurs

    @Test("Un conflit de version renvoie la version du serveur")
    func classifiesConflict() throws {
        let server = CKRecord(recordType: "Task", recordID: CKRecord.ID(recordName: UUID().uuidString, zoneID: CloudKitMapping.zoneID))
        let error = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: server])
        guard case .conflict(let record) = CloudKitMapping.classify(error) else {
            Issue.record("Un conflit était attendu")
            return
        }
        #expect(record.recordID == server.recordID)
    }

    @Test("Une très longue note voyage compressée, toujours chiffrée, et revient intacte")
    func longNoteIsPacked() throws {
        var note = Note(title: "Journal")
        note.setBlocks((0..<6_000).map { NoteBlock(text: "Aujourd'hui j'ai relu le chapitre trois, ligne \($0)") })
        let record = SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note))
        #expect(note.blocks.utf8.count > CloudKitMapping.packingThreshold)

        let cloud = CloudKitMapping.record(from: record)
        let packedRaw: Any? = cloud.encryptedValues["blocksPacked"]
        let plainRaw: Any? = cloud.encryptedValues["blocks"]
        let packed = try #require(packedRaw as? Data)
        #expect(plainRaw == nil)
        #expect(packed.count < note.blocks.utf8.count / 3)
        #expect(CloudKitMapping.fitsInOneRecord(record))
        #expect(try roundTrip(record).fields == record.fields)
    }

    @Test("Une note raccourcie efface sa version compressée sur le serveur")
    func shortenedNoteClearsPackedContent() throws {
        var note = Note(title: "Journal")
        note.setBlocks((0..<6_000).map { NoteBlock(text: "Une longue ligne de journal, numéro \($0)") })
        let long = SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note))
        let server = CloudKitMapping.record(from: long)

        note.setBlocks([NoteBlock(text: "Plus court")])
        let short = SyncRecord(
            key: long.key,
            fields: SyncCodec.fields(of: note),
            systemFields: CloudKitMapping.archiveSystemFields(of: server)
        )
        let cloud = CloudKitMapping.record(from: short)
        let packedRaw: Any? = cloud.encryptedValues["blocksPacked"]
        #expect(packedRaw == nil)
        // Sans cela, le serveur garderait l'ancienne version compressée, qui passerait avant le texte court.
        #expect(cloud.changedKeys().contains("blocksPacked"))
        #expect(try roundTrip(short).fields == short.fields)
    }

    @Test("Une note trop grosse même compressée ne tient pas dans un enregistrement, une tâche ordinaire si")
    func oversizedNoteDoesNotFit() {
        var note = Note(title: "Archive")
        // Des identifiants aléatoires se compressent mal : plus de 4 Mo de contenu.
        note.setBlocks((0..<80_000).map { _ in NoteBlock(text: UUID().uuidString) })
        let record = SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note))
        #expect(!CloudKitMapping.fitsInOneRecord(record))

        let task = TaskItem(title: "Appeler", details: "Le dentiste")
        #expect(CloudKitMapping.fitsInOneRecord(SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task))))
    }

    @Test("Un contenu compressé illisible fait ignorer la note plutôt que la recevoir vide")
    func corruptPackedContentIsIgnored() {
        let note = Note(title: "Journal")
        let cloud = CloudKitMapping.record(from: SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note)))
        cloud.encryptedValues["blocksPacked"] = Data("pas compressé".utf8) as NSData
        #expect(CloudKitMapping.syncRecord(from: cloud) == nil)
    }

    @Test("Chaque erreur du serveur a une réponse")
    func classifiesOtherErrors() {
        func kind(_ code: CKError.Code) -> String {
            switch CloudKitMapping.classify(CKError(code)) {
            case .conflict: "conflit"
            case .unknownItem: "inconnu"
            case .zoneNotFound: "zone"
            case .zoneDeletedByUser: "zone effacée"
            case .permissionDenied: "refus"
            case .quotaExceeded: "quota"
            case .retry: "renvoi"
            case .transient: "transitoire"
            case .other: "autre"
            }
        }
        #expect(kind(.unknownItem) == "inconnu")
        #expect(kind(.zoneNotFound) == "zone")
        // Effacée par l'utilisateur dans les réglages iCloud : surtout pas recréée et remplie à nouveau d'office.
        #expect(kind(.userDeletedZone) == "zone effacée")
        #expect(kind(.quotaExceeded) == "quota")
        #expect(kind(.batchRequestFailed) == "renvoi")
        #expect(kind(.networkUnavailable) == "transitoire")
        #expect(kind(.notAuthenticated) == "transitoire")
        // Plus de droit d'écriture sur un partage : la modification est abandonnée, pas renvoyée sans fin (D113).
        #expect(kind(.permissionFailure) == "refus")
        #expect(CloudKitMapping.isOffline(CKError(.networkUnavailable)))
        #expect(!CloudKitMapping.isOffline(CKError(.quotaExceeded)))
    }

    // MARK: - Partage (décision D113)

    @Test("La zone d'une autre personne se retrouve à partir du texte d'origine, et celle de l'utilisateur sans origine")
    func zoneOrigin() {
        #expect(CloudKitMapping.zoneID(origin: nil) == CloudKitMapping.zoneID)
        let zone = CKRecordZone.ID(zoneName: "Minglezy", ownerName: "_abc123")
        let origin = CloudKitMapping.origin(of: zone)
        #expect(CloudKitMapping.zoneID(origin: origin) == zone)
        // Une origine illisible retombe sur la zone de l'utilisateur plutôt que d'écrire ailleurs.
        #expect(CloudKitMapping.zoneID(origin: "n'importe quoi") == CloudKitMapping.zoneID)
    }

    @Test("Un élément reçu garde l'identifiant de la zone de son propriétaire à l'aller-retour")
    func receivedRecordKeepsItsZone() throws {
        let zone = CKRecordZone.ID(zoneName: "Minglezy", ownerName: "_abc123")
        let origin = CloudKitMapping.origin(of: zone)
        let note = Note(title: "Idée")
        let sync = SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note), origin: origin)

        let cloud = CloudKitMapping.record(from: sync)
        #expect(cloud.recordID.zoneID == zone)
        let back = try #require(CloudKitMapping.syncRecord(from: cloud, shared: true))
        #expect(back.origin == origin)
        // Venu de la base privée, le même enregistrement n'a pas d'origine.
        #expect(try #require(CloudKitMapping.syncRecord(from: cloud, shared: false)).origin == nil)
    }

    @Test("Une pièce jointe a sa note pour parent, dans la même zone : c'est ce qui la fait entrer dans le partage")
    func attachmentParent() throws {
        let noteId = UUID()
        let attachment = Attachment(noteId: noteId, localFileName: "x.jpg", mimeType: "image/jpeg", width: 4, height: 4)
        let sync = SyncRecord(key: RecordKey(.attachment, attachment.id), fields: SyncCodec.fields(of: attachment))

        let cloud = CloudKitMapping.record(from: sync)
        #expect(cloud.parent?.recordID == CloudKitMapping.recordID(for: RecordKey(.note, noteId)))

        let zone = CKRecordZone.ID(zoneName: "Minglezy", ownerName: "_abc123")
        let received = SyncRecord(
            key: sync.key, fields: sync.fields, origin: CloudKitMapping.origin(of: zone))
        #expect(CloudKitMapping.record(from: received).parent?.recordID.zoneID == zone)
    }

    @Test("Le nom du partage d'une note vient de sa référence `share`")
    func shareTokenOfRoot() throws {
        let note = Note(title: "Idée")
        let cloud = CloudKitMapping.record(from: SyncRecord(key: RecordKey(.note, note.id), fields: SyncCodec.fields(of: note)))
        #expect(try #require(CloudKitMapping.syncRecord(from: cloud)).shareToken == nil)

        let share = CKShare(rootRecord: cloud)
        #expect(cloud.share?.recordID == share.recordID)
        #expect(try #require(CloudKitMapping.syncRecord(from: cloud)).shareToken == share.recordID.recordName)
        #expect(CloudKitMapping.snapshot(from: share).token == share.recordID.recordName)
    }
}
