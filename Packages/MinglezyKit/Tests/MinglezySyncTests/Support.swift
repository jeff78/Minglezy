import CoreGraphics
import Foundation
import GRDB
import ImageIO
import MinglezyCore

@testable import MinglezySync

/// Un faux iCloud : un serveur en mémoire qui se comporte comme CloudKit pour ce qui nous intéresse.
/// Il refuse un enregistrement dont la version n'est pas la dernière (`serverRecordChanged`), garde un journal
/// des changements pour que chaque appareil récupère ce qu'il n'a pas encore vu, et peut être coupé du réseau.
final class FakeCloud: @unchecked Sendable {
    enum SaveResult {
        case saved(SyncRecord)
        case conflict(SyncRecord)
        /// L'appareil croit que le serveur connaît l'élément, mais il a été supprimé (`unknownItem`).
        case missing
    }

    fileprivate struct JournalEntry {
        let token: Int
        let key: RecordKey
        let isDeletion: Bool
    }

    /// Ce qui a changé sur le serveur depuis un jeton.
    struct Changes {
        var saves: [SyncRecord]
        var deletions: [RecordKey]
        var token: Int
    }

    fileprivate struct Stored {
        var fields: SyncFields
        var asset: Data?
        var version: Int
        /// Qui a modifié l'enregistrement en dernier.
        var modifier: String
    }
    // `records` et `journal` sont lus par les ajouts de partage plus bas.

    fileprivate var records: [RecordKey: Stored] = [:]
    fileprivate var journal: [JournalEntry] = []
    fileprivate var counter = 0
    private let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    /// Faux quand le réseau est coupé : les appareils n'échangent plus rien.
    var isOnline = true

    // MARK: - Partage (décision D113)

    /// Le propriétaire de cette zone : son nom sert aussi de zone pour les personnes avec qui il partage.
    let ownerName: String

    init(ownerName: String = "alice") {
        self.ownerName = ownerName
    }

    /// Ce que les invités voient d'où vient un élément.
    var origin: String { "zone:\(ownerName)" }

    struct FakeShare {
        var token: String
        var participants: [String: ShareRole]
    }

    /// Les partages, par note.
    private(set) var shares: [UUID: FakeShare] = [:]

    func token(forNote id: UUID) -> String? { shares[id]?.token }

    /// Invite `name` à la note, avec ce droit. Le premier partage crée le `CKShare`.
    func share(note id: UUID, with name: String, role: ShareRole) {
        var share = shares[id] ?? FakeShare(token: "Share-\(id.uuidString)", participants: [:])
        share.participants[name] = role
        shares[id] = share
        touch(id)
    }

    /// Même chose pour un dossier : la racine d'un partage est une note ou un dossier.
    func share(folder id: UUID, with name: String, role: ShareRole) { share(note: id, with: name, role: role) }
    func unshare(folder id: UUID, name: String? = nil) { unshare(note: id, name: name) }

    /// Retire une personne, ou tout le monde quand `name` est vide : le partage disparaît.
    func unshare(note id: UUID, name: String? = nil) {
        guard var share = shares[id] else { return }
        if let name { share.participants[name] = nil } else { share.participants = [:] }
        shares[id] = share.participants.isEmpty ? nil : share
        touch(id)
    }

    /// La note change dans le journal : sa référence au partage a changé, comme dans CloudKit.
    private func touch(_ id: UUID) {
        let key = [RecordKey(.note, id), RecordKey(.space, id)].first { records[$0] != nil }
        guard let key else { return }
        counter += 1
        records[key]?.version = counter
        journal.append(JournalEntry(token: counter, key: key, isDeletion: false))
    }

    func snapshot(of id: UUID, for viewer: String?) -> ShareSnapshot? {
        guard let share = shares[id] else { return nil }
        var people = [SharedPerson(id: ownerName, name: ownerName.capitalized, role: .owner, isCurrentUser: viewer == nil)]
        for (name, role) in share.participants.sorted(by: { $0.key < $1.key }) {
            people.append(SharedPerson(id: name, name: name.capitalized, role: role, isCurrentUser: viewer == name))
        }
        return ShareSnapshot(token: share.token, role: viewer.flatMap { share.participants[$0] } ?? .owner, participants: people)
    }

    /// La racine du partage dont fait partie un enregistrement : lui-même s'il est partagé, sinon son dossier ou le dossier de ses
    /// parents, sinon sa note pour une pièce jointe.
    private func shareRoot(of key: RecordKey, fields: SyncFields? = nil) -> UUID? {
        let fields = fields ?? records[key]?.fields ?? [:]
        func spaceRoot(_ id: UUID?) -> UUID? {
            var current = id
            var depth = 0
            while let space = current, depth < 4 {
                if shares[space] != nil { return space }
                current = records[RecordKey(.space, space)]?.fields.uuid("parentId")
                depth += 1
            }
            return nil
        }
        if shares[key.id] != nil { return key.id }
        switch key.kind {
        case .note, .task: return spaceRoot(fields.uuid("spaceId"))
        case .space: return spaceRoot(fields.uuid("parentId"))
        case .attachment:
            guard let noteId = fields.uuid("noteId") else { return nil }
            let note = RecordKey(.note, noteId)
            return shareRoot(of: note)
        default: return nil
        }
    }

    private func role(of name: String, for key: RecordKey, fields: SyncFields? = nil) -> ShareRole? {
        shareRoot(of: key, fields: fields).flatMap { shares[$0]?.participants[name] }
    }

    enum SharedSaveResult {
        case saved(SyncRecord)
        case conflict(SyncRecord)
        case missing
        /// `permissionFailure` : la personne n'a pas le droit d'écrire.
        case denied
    }

    /// Un invité envoie une modification. Le serveur la refuse sans droit d'écriture.
    func saveShared(_ record: SyncRecord, by name: String) -> SharedSaveResult {
        // Un élément neuf d'un invité (pièce jointe, note ou tâche dans un dossier partagé) entre dans le partage de ce qui le contient.
        guard role(of: name, for: record.key, fields: record.fields) == .readWrite else { return .denied }
        switch save(record, by: name) {
        case .saved: return .saved(syncRecord(for: record.key, records[record.key]!, viewer: name))
        case .conflict: return .conflict(syncRecord(for: record.key, records[record.key]!, viewer: name))
        case .missing: return .missing
        }
    }

    /// Ce qu'un invité voit : les éléments de ses notes partagées modifiés depuis `token`, et les partages qui lui restent.
    struct SharedChanges {
        var saves: [SyncRecord]
        var snapshots: [ShareSnapshot]
        var token: Int
    }

    func sharedChanges(for name: String, since token: Int) -> SharedChanges {
        let all = changes(since: token)
        let saves = all.saves.compactMap { record -> SyncRecord? in
            guard role(of: name, for: record.key) != nil, let stored = records[record.key] else { return nil }
            return syncRecord(for: record.key, stored, viewer: name)
        }
        let snapshots = shares.compactMap { id, share in
            share.participants[name] == nil ? nil : snapshot(of: id, for: name)
        }
        return SharedChanges(saves: saves, snapshots: snapshots, token: all.token)
    }

    var recordCount: Int { records.count }

    func fields(of key: RecordKey) -> SyncFields? { records[key]?.fields }

    /// Le fichier envoyé avec cet enregistrement, tel que le serveur le garde.
    func asset(of key: RecordKey) -> Data? { records[key]?.asset }

    func save(_ record: SyncRecord, by name: String? = nil) -> SaveResult {
        let sentVersion = record.systemFields.flatMap { String(bytes: $0, encoding: .utf8).flatMap { Int($0) } }
        if let existing = records[record.key] {
            if sentVersion != existing.version { return .conflict(syncRecord(for: record.key, existing)) }
        } else if sentVersion != nil {
            return .missing
        }
        counter += 1
        let stored = Stored(
            fields: record.fields,
            asset: record.assetURL.flatMap { try? Data(contentsOf: $0) },
            version: counter,
            modifier: name ?? ownerName
        )
        records[record.key] = stored
        journal.append(JournalEntry(token: counter, key: record.key, isDeletion: false))
        return .saved(syncRecord(for: record.key, stored))
    }

    func delete(_ key: RecordKey) {
        guard records.removeValue(forKey: key) != nil else { return }
        counter += 1
        journal.append(JournalEntry(token: counter, key: key, isDeletion: true))
    }

    /// Ce qui a changé depuis `token`, et le nouveau jeton.
    func changes(since token: Int) -> Changes {
        var latest: [RecordKey: (token: Int, isDeletion: Bool)] = [:]
        for entry in journal where entry.token > token {
            latest[entry.key] = (entry.token, entry.isDeletion)
        }
        var saves: [SyncRecord] = []
        var deletions: [RecordKey] = []
        for (key, entry) in latest.sorted(by: { $0.value.token < $1.value.token }) {
            if entry.isDeletion {
                deletions.append(key)
            } else if let stored = records[key] {
                saves.append(syncRecord(for: key, stored))
            }
        }
        return Changes(saves: saves, deletions: deletions, token: counter)
    }

    fileprivate func syncRecord(for key: RecordKey, _ stored: Stored, viewer: String? = nil) -> SyncRecord {
        var url: URL?
        if let asset = stored.asset {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appending(path: "\(key.id.uuidString)-\(stored.version)")
            try? asset.write(to: file)
            url = file
        }
        return SyncRecord(
            key: key,
            fields: stored.fields,
            assetURL: url,
            systemFields: Data(String(stored.version).utf8),
            origin: viewer == nil ? nil : origin,
            shareToken: key.kind == .note || key.kind == .space ? shares[key.id]?.token : nil,
            // Comme CloudKit : vide quand c'est celui qui regarde qui a modifié en dernier.
            modifiedBy: stored.modifier == (viewer ?? ownerName) ? nil : stored.modifier
        )
    }
}

/// Un appareil : sa propre base, ses propres images, son propre `SyncStore`.
/// `sync(with:)` fait ce que fait le moteur CloudKit : envoyer la file, puis récupérer les changements.
final class FakeDevice: @unchecked Sendable {
    let name: String
    let database: AppDatabase
    let attachments: AttachmentStore
    let reminders = RecordingReminders()
    let store: SyncStore
    let services: AppServices
    private var token = 0
    private var sharedTokens: [String: Int] = [:]

    init(_ name: String = "iPhone") throws {
        self.name = name
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        database = try AppDatabase.inMemory()
        attachments = AttachmentStore(directory: directory)
        store = SyncStore(database: database, attachments: attachments, reminders: reminders)
        services = AppServices(database: database, attachments: attachments, reminders: reminders, lockIterations: 1_000)
    }

    /// Un tour d'envoi puis de réception. Plusieurs tours sont parfois nécessaires après un conflit.
    func sync(with cloud: FakeCloud, rounds: Int = 1) async throws {
        guard cloud.isOnline else { return }
        for _ in 0..<rounds {
            try await send(to: cloud)
            let changes = cloud.changes(since: token)
            token = changes.token
            activities += try await store.apply(saves: changes.saves, deletions: changes.deletions).activities
            // Ses propres partages : qui est dedans.
            for id in cloud.shares.keys {
                if let snapshot = cloud.snapshot(of: id, for: nil) { try await store.applyShare(snapshot) }
            }
        }
    }

    /// Un tour avec la zone d'une autre personne, en tant que `account` : envoyer ses modifications des notes reçues, puis
    /// recevoir ce qui est partagé, et retirer ce qui ne l'est plus. Ce que fait le second moteur, sur la base partagée.
    func syncShared(with cloud: FakeCloud, as account: String, rounds: Int = 1) async throws {
        guard cloud.isOnline else { return }
        for _ in 0..<rounds {
            try await store.dropUnchangedReceivedSaves()
            let pending = try await store.pendingChanges().filter { $0.operation == .save }
            let origins = try await store.origins(of: pending.map(\.key))
            let mine = pending.filter { origins[$0.key.id] == cloud.origin }
            let outgoing = try await store.outgoing(mine.map(\.key))
            for change in mine {
                guard let record = outgoing[change.key] else { continue }
                switch cloud.saveShared(record, by: account) {
                case .saved(let saved): try await store.didSave([saved])
                case .conflict(let server): try await store.apply(saves: [server])
                case .missing: try await store.forgetServerRecord(id: change.key.id)
                case .denied: deniedSaves.append(change.key)
                }
            }
            let changes = cloud.sharedChanges(for: account, since: sharedTokens[cloud.ownerName] ?? 0)
            sharedTokens[cloud.ownerName] = changes.token
            activities += try await store.apply(saves: changes.saves).activities
            for snapshot in changes.snapshots { try await store.applyShare(snapshot) }
            // Un partage qui n'est plus là : la note disparaît d'ici.
            let active = Set(changes.snapshots.map(\.token))
            for info in try await database.reader.read({ db in try ShareInfo.filter(Column("origin") == cloud.origin).fetchAll(db) })
            where !active.contains(info.shareToken ?? "") {
                try await store.removeShare(token: info.shareToken ?? "")
            }
        }
    }

    /// Ce que d'autres ont fait dans ce qui est partagé, tel que la synchronisation l'a signalé.
    private(set) var activities: [ShareActivity] = []

    /// Les envois que le serveur a refusés faute de droit d'écriture.
    private(set) var deniedSaves: [RecordKey] = []

    private func send(to cloud: FakeCloud) async throws {
        // Une note reçue d'une autre personne ne va jamais dans la zone de cet utilisateur.
        let all = try await store.pendingChanges()
        let foreign = try await store.origins(of: all.map(\.key))
        let pending = all.filter { foreign[$0.key.id] == nil }
        let outgoing = try await store.outgoing(pending.filter { $0.operation == .save }.map(\.key))
        for change in pending {
            switch change.operation {
            case .save:
                guard let record = outgoing[change.key] else { continue }
                switch cloud.save(record) {
                case .saved(let saved):
                    try await store.didSave([saved])
                case .conflict(let server):
                    try await store.apply(saves: [server])
                case .missing:
                    try await store.forgetServerRecord(id: change.key.id)
                }
            case .delete:
                cloud.delete(change.key)
                try await store.didDelete([change.key])
            }
        }
    }

    /// Ce que fait l'app quand le compte iCloud change : oublier le serveur et tout renvoyer.
    func switchAccount() async throws {
        token = 0
        try await store.forgetServerState()
        try await store.markEverythingPending()
    }

    // MARK: - Lecture

    func note(_ id: UUID) async throws -> Note? { try await services.notes.note(id: id) }
    func task(_ id: UUID) async throws -> TaskItem? { try await services.tasks.task(id: id) }
    func space(_ id: UUID) async throws -> Space? { try await services.spaces.space(id: id) }

    func allNotes() async throws -> [Note] {
        try await database.reader.read { db in try Note.order(Column("createdAt")).fetchAll(db) }
    }

    func pending() async throws -> [PendingChange] { try await store.pendingChanges() }
}

/// Un planificateur de rappels qui note ce qu'on lui demande.
final class RecordingReminders: ReminderScheduling, @unchecked Sendable {
    private(set) var synced: [TaskItem] = []
    func requestPermission() async -> Bool { true }
    func isPermissionDenied() async -> Bool { false }
    func sync(_ task: TaskItem) async { synced.append(task) }
}

/// Une date fixe, à la milliseconde, pour ne pas dépendre de l'horloge.
func moment(_ seconds: Double) -> Date {
    Date(timeIntervalSince1970: 1_800_000_000 + seconds)
}

/// Un JPEG minimal mais valide, pour tester les images.
func sampleJPEG(side: Int = 8) -> Data {
    ImageEncoder.jpeg(from: sampleImageData(side: side))?.data ?? Data()
}

private func sampleImageData(side: Int) -> Data {
    let context = CGContext(
        data: nil,
        width: side,
        height: side,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )
    context?.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1)
    context?.fill(CGRect(x: 0, y: 0, width: side, height: side))
    let output = NSMutableData()
    if let image = context?.makeImage(),
        let destination = CGImageDestinationCreateWithData(output, "public.png" as CFString, 1, nil)
    {
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationFinalize(destination)
    }
    return output as Data
}

func content(_ text: String) -> [NoteBlock] {
    [NoteBlock(kind: .paragraph, text: text)]
}

func makeNote(_ title: String, _ text: String, spaceId: UUID? = nil) -> Note {
    var note = Note(title: title, spaceId: spaceId)
    note.setBlocks(content(text))
    return note
}
