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
            isFavorite: true
        )
        task.status = .done
        task.completedAt = moment(10)
        let record = SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task))

        #expect(try roundTrip(record).fields == record.fields)
    }

    @Test("Un espace et une pièce jointe font l'aller-retour sans perte")
    func spaceAndAttachmentRoundTrip() throws {
        let space = Space(kind: .project, name: "Voyage", status: .done, parentId: UUID(), sortOrder: 2.5, color: "bleu")
        let spaceRecord = SyncRecord(key: RecordKey(.space, space.id), fields: SyncCodec.fields(of: space))
        #expect(try roundTrip(spaceRecord).fields == spaceRecord.fields)

        let attachment = Attachment(noteId: UUID(), localFileName: "x.jpg", mimeType: "image/jpeg", width: 800, height: 600)
        let attachmentRecord = SyncRecord(key: RecordKey(.attachment, attachment.id), fields: SyncCodec.fields(of: attachment))
        #expect(try roundTrip(attachmentRecord).fields == attachmentRecord.fields)
    }

    @Test("Les champs absents restent absents")
    func missingFieldsStayMissing() throws {
        let task = TaskItem(title: "Seul")
        let record = SyncRecord(key: RecordKey(.task, task.id), fields: SyncCodec.fields(of: task))
        let back = try roundTrip(record)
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
            from: SyncRecord(key: RecordKey(.space, id), fields: SyncCodec.fields(of: Space(id: id, kind: .folder, name: "A")))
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

    @Test("Chaque erreur du serveur a une réponse")
    func classifiesOtherErrors() {
        func kind(_ code: CKError.Code) -> String {
            switch CloudKitMapping.classify(CKError(code)) {
            case .conflict: "conflit"
            case .unknownItem: "inconnu"
            case .zoneNotFound: "zone"
            case .zoneDeletedByUser: "zone effacée"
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
        #expect(kind(.permissionFailure) == "autre")
        #expect(CloudKitMapping.isOffline(CKError(.networkUnavailable)))
        #expect(!CloudKitMapping.isOffline(CKError(.quotaExceeded)))
    }
}
