import CloudKit
import Foundation
import MinglezyCore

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
            "status": .text, "completedAt": .date, "spaceId": .id, "sourceNoteId": .id, "isFavorite": .flag, "recurrence": .text,
            "recurrenceRule": .text, "checklist": .text, "sortOrder": .real,
            "extraReminders": .text, "startMinute": .integer, "durationMinutes": .integer,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .space: [
            "name": .text, "parentId": .id, "sortOrder": .real, "color": .text, "isPinned": .flag,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .smartFolder: [
            "name": .text, "rules": .text, "sortOrder": .real,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .smartTaskList: [
            "name": .text, "rules": .text, "sortOrder": .real,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .noteLock: [
            "keys": .text,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
        .attachment: [
            "noteId": .id, "mimeType": .text, "width": .integer, "height": .integer, "localFileName": .text,
            "createdAt": .date, "updatedAt": .date, "deletedAt": .date,
        ],
    ]

    /// Le champ qui porte le fichier d'une pièce jointe.
    private static let assetField = "asset"

    /// Le champ qui porte le contenu d'une note.
    private static let blocksField = "blocks"
    /// Le contenu d'une note quand il voyage compressé. Il est chiffré de bout en bout comme le texte,
    /// ce qu'un `CKAsset` n'aurait pas été pour tous les comptes iCloud.
    private static let packedBlocksField = "blocksPacked"
    /// Au-delà de 200 Ko, le contenu d'une note voyage compressé. Un enregistrement CloudKit ne peut pas dépasser 1 Mo,
    /// fichiers à part : sans cela, une longue note ne partirait jamais.
    static let packingThreshold = 200_000
    /// Au-delà, un enregistrement ne part pas. Il resterait trop peu de marge sous le 1 Mo de CloudKit pour le chiffrement
    /// et les métadonnées : le serveur le refuserait, et il pourrait être renvoyé sans fin.
    static let maximumPayload = 800_000

    // MARK: - Identifiants

    static func recordID(for key: RecordKey, origin: String? = nil) -> CKRecord.ID {
        CKRecord.ID(recordName: key.id.uuidString, zoneID: zoneID(origin: origin))
    }

    /// Ce qui contient l'élément, pour le partage par hiérarchie.
    static func parentKey(of sync: SyncRecord) -> RecordKey? {
        switch sync.key.kind {
        case .attachment: sync.fields.uuid("noteId").map { RecordKey(.note, $0) }
        case .note, .task: sync.fields.uuid("spaceId").map { RecordKey(.space, $0) }
        case .space: sync.fields.uuid("parentId").map { RecordKey(.space, $0) }
        default: nil
        }
    }

    // MARK: - Zones des autres personnes (décision D113)

    /// La zone d'où vient un élément : celle de l'utilisateur, ou celle d'une personne qui a partagé avec lui.
    /// Le texte `origin` est « propriétaire|zone », opaque pour tout le reste de l'app.
    static func zoneID(origin: String?) -> CKRecordZone.ID {
        guard let origin else { return zoneID }
        let parts = origin.split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return zoneID }
        return CKRecordZone.ID(zoneName: parts[1], ownerName: parts[0])
    }

    static func origin(of zoneID: CKRecordZone.ID) -> String {
        "\(zoneID.ownerName)|\(zoneID.zoneName)"
    }

    /// La personne qui a modifié l'enregistrement en dernier. Vide pour l'utilisateur lui-même, que CloudKit désigne par un nom spécial.
    static func modifier(of record: CKRecord) -> String? {
        guard let name = record.lastModifiedUserRecordID?.recordName, name != CKCurrentUserDefaultName else { return nil }
        return name
    }

    /// Le nom du partage d'un enregistrement racine.
    static func shareToken(of record: CKRecord) -> String? {
        record.share?.recordID.recordName
    }

    /// L'état d'un `CKShare` sous la forme neutre de l'app : des personnes avec un nom et un droit, rien de CloudKit.
    static func snapshot(from share: CKShare) -> ShareSnapshot {
        let current = share.currentUserParticipant
        var people: [SharedPerson] = []
        for (index, participant) in share.participants.enumerated() where participant.acceptanceStatus != .removed {
            people.append(
                SharedPerson(
                    id: participant.userIdentity.userRecordID?.recordName ?? "invite-\(index)",
                    name: displayName(of: participant),
                    role: role(of: participant),
                    isCurrentUser: participant === current || participant.userIdentity.userRecordID == current?.userIdentity.userRecordID
                        && current != nil
                )
            )
        }
        // Sans participant courant connu, par prudence : lecture seule.
        return ShareSnapshot(token: share.recordID.recordName, role: current.map(role(of:)) ?? .readOnly, participants: people)
    }

    private static func role(of participant: CKShare.Participant) -> ShareRole {
        if participant.role == .owner { return .owner }
        return participant.permission == .readWrite ? .readWrite : .readOnly
    }

    private static func displayName(of participant: CKShare.Participant) -> String {
        let identity = participant.userIdentity
        if let components = identity.nameComponents {
            let name = PersonNameComponentsFormatter().string(from: components)
            if !name.isEmpty { return name }
        }
        return identity.lookupInfo?.emailAddress ?? identity.lookupInfo?.phoneNumber ?? SharedPerson.guestName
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
            restored.recordType == sync.key.kind.recordType, restored.recordID == recordID(for: sync.key, origin: sync.origin)
        {
            record = restored
        } else {
            record = CKRecord(recordType: sync.key.kind.recordType, recordID: recordID(for: sync.key, origin: sync.origin))
        }
        // Chaque élément a pour parent ce qui le contient : une pièce jointe sa note, une note ou une tâche son dossier, un
        // sous-dossier son dossier. Le lien `parent` fait entrer l'élément dans le partage de ce qui le contient (décision D113).
        if let parent = parentKey(of: sync) {
            record.parent = CKRecord.Reference(recordID: recordID(for: parent, origin: sync.origin), action: .none)
        }
        let encrypted = sync.key.kind.encryptedFields
        let packed = sync.key.kind == .note ? packedBlocks(of: sync.fields) : nil
        for (name, type) in schema[sync.key.kind] ?? [:] {
            // Compressé, le contenu d'une note passe par son propre champ.
            let value: (any CKRecordValueProtocol)? =
                name == blocksField && packed != nil ? nil : sync.fields[name].flatMap { cloudValue($0, as: type) }
            if encrypted.contains(name) {
                record.encryptedValues[name] = value
            } else {
                record[name] = value
            }
        }
        if sync.key.kind == .note {
            // Écrit à chaque envoi, même vide : une note raccourcie efface son ancienne version compressée.
            record.encryptedValues[packedBlocksField] = packed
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
    /// `shared` est vrai pour un enregistrement venu de la base partagée, donc de la zone d'une autre personne.
    static func syncRecord(from record: CKRecord, shared: Bool = false) -> SyncRecord? {
        guard let key = key(for: record.recordID, recordType: record.recordType) else { return nil }
        let encrypted = key.kind.encryptedFields

        var fields = SyncFields()
        for (name, type) in schema[key.kind] ?? [:] {
            // Un champ devenu chiffré (la liste d'éléments, D147) se relit encore en clair sur un ancien enregistrement.
            let raw: Any? = encrypted.contains(name) ? (record.encryptedValues[name] ?? record[name]) : record[name]
            if let value = syncValue(raw, as: type) {
                fields[name] = value
            }
        }
        let packedRaw: Any? = key.kind == .note ? record.encryptedValues[packedBlocksField] : nil
        if let packed = packedRaw as? Data {
            // Illisible, la note est ignorée plutôt que reçue vide : elle effacerait le texte gardé sur cet iPhone.
            guard let text = unpackedBlocks(packed) else { return nil }
            fields[blocksField] = .text(text)
        }
        let asset = (record[assetField] as? CKAsset)?.fileURL
        return SyncRecord(
            key: key,
            fields: fields,
            assetURL: asset,
            systemFields: archiveSystemFields(of: record),
            origin: shared ? origin(of: record.recordID.zoneID) : nil,
            shareToken: key.kind == .note || key.kind == .space ? shareToken(of: record) : nil,
            modifiedBy: modifier(of: record)
        )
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

    // MARK: - Longues notes

    /// Le contenu d'une note compressé s'il dépasse `packingThreshold`, sinon `nil`.
    static func packedBlocks(of fields: SyncFields) -> Data? {
        guard let text = fields.text(blocksField), text.utf8.count > packingThreshold else { return nil }
        return try? (Data(text.utf8) as NSData).compressed(using: .lzfse) as Data
    }

    static func unpackedBlocks(_ data: Data) -> String? {
        guard let raw = try? (data as NSData).decompressed(using: .lzfse) as Data else { return nil }
        return String(bytes: raw, encoding: .utf8)
    }

    /// La taille approximative de ce que l'enregistrement envoie, fichiers à part, contenu compressé s'il le faut.
    static func estimatedPayload(of sync: SyncRecord) -> Int {
        let packed = sync.key.kind == .note ? packedBlocks(of: sync.fields) : nil
        return sync.fields.reduce(into: 0) { total, field in
            if field.key == blocksField, let packed {
                total += packed.count
                return
            }
            switch field.value {
            case .text(let text), .digest(let text): total += text.utf8.count
            case .id: total += 36
            case .integer, .real, .date, .flag: total += 8
            }
        }
    }

    /// Faux si l'élément ne tient pas dans un enregistrement CloudKit, même compressé.
    static func fitsInOneRecord(_ sync: SyncRecord) -> Bool {
        estimatedPayload(of: sync) <= maximumPayload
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
        /// L'utilisateur n'a plus le droit d'écrire dans ce partage (décision D113) : sa modification ne partira pas.
        case permissionDenied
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
        case .permissionFailure: return .permissionDenied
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
