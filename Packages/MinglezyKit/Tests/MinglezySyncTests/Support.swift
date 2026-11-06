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

    private struct JournalEntry {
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

    private struct Stored {
        var fields: SyncFields
        var asset: Data?
        var version: Int
    }

    private var records: [RecordKey: Stored] = [:]
    private var journal: [JournalEntry] = []
    private var counter = 0
    private let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    /// Faux quand le réseau est coupé : les appareils n'échangent plus rien.
    var isOnline = true

    var recordCount: Int { records.count }

    func fields(of key: RecordKey) -> SyncFields? { records[key]?.fields }

    func save(_ record: SyncRecord) -> SaveResult {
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
            version: counter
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

    private func syncRecord(for key: RecordKey, _ stored: Stored) -> SyncRecord {
        var url: URL?
        if let asset = stored.asset {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let file = directory.appending(path: "\(key.id.uuidString)-\(stored.version)")
            try? asset.write(to: file)
            url = file
        }
        return SyncRecord(key: key, fields: stored.fields, assetURL: url, systemFields: Data(String(stored.version).utf8))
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
            try await store.apply(saves: changes.saves, deletions: changes.deletions)
        }
    }

    private func send(to cloud: FakeCloud) async throws {
        let pending = try await store.pendingChanges()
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
