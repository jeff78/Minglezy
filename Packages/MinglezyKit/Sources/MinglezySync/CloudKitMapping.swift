import CloudKit
import Foundation

/// Passage entre nos enregistrements neutres et les `CKRecord` de CloudKit.
///
/// Les champs de texte de l'utilisateur (titres, contenu des notes, noms) passent par `encryptedValues` :
/// CloudKit les chiffre de bout en bout, même Apple ne peut pas les lire.
enum CloudKitMapping {
    /// La zone de l'utilisateur dans sa base privée. Une zone dédiée est nécessaire pour `CKSyncEngine`.
    static let zoneID = CKRecordZone.ID(zoneName: "Minglezy", ownerName: CKCurrentUserDefaultName)

    private enum FieldType {
        case text, integer, real, date, flag, id
    }

    /// Les champs de chaque sorte d'élément et leur type. Un champ absent ici n'est ni lu ni écrit.
    private static let schema: [SyncKind: [String: FieldType]] = [
        .note: [
            "title": .text, "blocks": .text, "spaceId": .id, "isFavorite": .flag,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .task: [
            "title": .text, "details": .text, "dueAt": .date, "reminderAt": .date, "priority": .integer,
            "status": .text, "completedAt": .date, "spaceId": .id, "sourceNoteId": .id, "isFavorite": .flag,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .space: [
            "kind": .text, "name": .text, "status": .text, "parentId": .id, "sortOrder": .real, "color": .text,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .attachment: [
            "noteId": .id, "mimeType": .text, "width": .integer, "height": .integer,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
    ]

    /// Le champ qui porte le fichier d'une pièce jointe.
    private static let assetField = "asset"

    // MARK: - Identifiants

    static func recordID(for key: RecordKey) -> CKRecord.ID {
        CKRecord.ID(recordName: key.id.uuidString, zoneID: zoneID)
    }

    static func id(of recordID: CKRecord.ID) -> UUID? {
        UUID(uuidString: recordID.recordName)
    }

    static func key(for recordID: CKRecord.ID, recordType: String) -> RecordKey? {
        guard let kind = SyncKind(recordType: recordType), let id = id(of: recordID) else { return nil }
        return RecordKey(kind, id)
    }

    // MARK: - Métadonnées du serveur

    /// Les métadonnées du serveur d'un enregistrement (version, zone), sans ses champs.
    static func archiveSystemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    private static func restore(systemFields data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }

    // MARK: - Nous vers CloudKit

    static func record(from sync: SyncRecord) -> CKRecord {
        let record: CKRecord
        if let data = sync.systemFields, let restored = restore(systemFields: data),
            restored.recordType == sync.key.kind.recordType, restored.recordID == recordID(for: sync.key)
        {
            record = restored
        } else {
            record = CKRecord(recordType: sync.key.kind.recordType, recordID: recordID(for: sync.key))
        }

        let encrypted = sync.key.kind.encryptedFields
        for (name, type) in schema[sync.key.kind] ?? [:] {
            let value = sync.fields[name].flatMap { cloudValue($0, as: type) }
            if encrypted.contains(name) {
                record.encryptedValues[name] = value
            } else {
                record[name] = value
            }
        }
        if let url = sync.assetURL {
            record[assetField] = CKAsset(fileURL: url)
        }
        return record
    }

    private static func cloudValue(_ value: SyncValue, as type: FieldType) -> (any CKRecordValueProtocol)? {
        switch value {
        case .text(let text): text
        case .integer(let number): number
        case .real(let number): number
        case .date(let milliseconds): Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        case .flag(let flag): Int64(flag ? 1 : 0)
        case .id(let id): id.uuidString
        case .digest: nil
        }
    }

    // MARK: - CloudKit vers nous

    /// `nil` si le type d'enregistrement ou son nom ne sont pas les nôtres.
    static func syncRecord(from record: CKRecord) -> SyncRecord? {
        guard let key = key(for: record.recordID, recordType: record.recordType) else { return nil }
        let encrypted = key.kind.encryptedFields

        var fields = SyncFields()
        for (name, type) in schema[key.kind] ?? [:] {
            let raw: Any? = encrypted.contains(name) ? record.encryptedValues[name] : record[name]
            if let value = syncValue(raw, as: type) {
                fields[name] = value
            }
        }
        let asset = (record[assetField] as? CKAsset)?.fileURL
        return SyncRecord(key: key, fields: fields, assetURL: asset, systemFields: archiveSystemFields(of: record))
    }

    private static func syncValue(_ raw: Any?, as type: FieldType) -> SyncValue? {
        guard let raw else { return nil }
        switch type {
        case .text:
            return (raw as? String).map(SyncValue.text)
        case .integer:
            return (raw as? NSNumber).map { .integer($0.int64Value) }
        case .real:
            return (raw as? NSNumber).map { .real($0.doubleValue) }
        case .date:
            return (raw as? Date).map { SyncValue.date($0) }
        case .flag:
            return (raw as? NSNumber).map { .flag($0.int64Value != 0) }
        case .id:
            return (raw as? String).flatMap(UUID.init(uuidString:)).map(SyncValue.id)
        }
    }

    // MARK: - Erreurs

    /// Ce qu'il faut faire d'un enregistrement que le serveur a refusé.
    enum SaveFailure {
        /// Le serveur a une version plus récente : la fusionner puis renvoyer.
        case conflict(CKRecord)
        /// Le serveur ne connaît plus l'enregistrement : le renvoyer comme neuf.
        case unknownItem
        /// La zone n'existe pas : jamais créée, ou effacée depuis un autre appareil.
        case zoneNotFound
        /// L'utilisateur a effacé les données de l'app depuis les réglages iCloud de l'iPhone. Apple demande de ne rien
        /// renvoyer sans son accord : la zone n'est jamais recréée d'office.
        case zoneDeletedByUser
        /// Le stockage iCloud de l'utilisateur est plein.
        case quotaExceeded
        /// Un autre enregistrement du lot a échoué : renvoyer celui-ci.
        case retry
        /// Le moteur réessaiera tout seul (réseau, service occupé, pas de compte).
        case transient
        case other
    }

    static func classify(_ error: any Error) -> SaveFailure {
        guard let error = error as? CKError else { return .other }
        switch error.code {
        case .serverRecordChanged:
            if let server = error.serverRecord { return .conflict(server) }
            return .retry
        case .unknownItem: return .unknownItem
        case .zoneNotFound: return .zoneNotFound
        case .userDeletedZone: return .zoneDeletedByUser
        case .quotaExceeded: return .quotaExceeded
        case .batchRequestFailed, .limitExceeded: return .retry
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy,
            .notAuthenticated, .operationCancelled, .accountTemporarilyUnavailable:
            return .transient
        default: return .other
        }
    }

    /// Vrai si l'erreur vient d'un réseau absent ou instable.
    static func isOffline(_ error: any Error) -> Bool {
        guard let error = error as? CKError else { return false }
        return error.code == .networkUnavailable || error.code == .networkFailure
    }
}
