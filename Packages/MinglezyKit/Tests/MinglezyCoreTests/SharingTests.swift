import Foundation
import Testing

@testable import MinglezyCore

@Suite("Partage : règles et droits")
struct SharingTests {
    private func services() throws -> AppServices {
        try AppServices(
            database: AppDatabase.inMemory(),
            attachments: AttachmentStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)),
            lockIterations: 1_000
        )
    }

    @Test("Une note ordinaire peut être partagée")
    func plain() async throws {
        let services = try services()
        let note = Note(title: "Idée", blocks: #"[{"kind":"paragraph","text":"texte"}]"#, plainText: "texte")
        try await services.notes.save(note)
        #expect(try await services.shares.blocker(forNote: note.id) == nil)
    }

    @Test("Une note verrouillée, avec des tâches liées, reçue ou à la corbeille ne peut pas être partagée")
    func blockers() async throws {
        let services = try services()

        var locked = Note(title: "Secret", blocks: NoteCipher.prefix + "AAAA")
        locked.plainText = ""
        #expect(ShareRepository.blocker(for: locked, info: nil) == .locked)

        let linked = Note(title: "Liste", blocks: #"[{"kind":"checkbox","text":"lait","taskId":"6E6F7465-4C4F-434B-8000-000000000009"}]"#)
        #expect(ShareRepository.blocker(for: linked, info: nil) == .linkedTasks)

        let received = Note(title: "Reçue")
        #expect(ShareRepository.blocker(for: received, info: ShareInfo(itemId: received.id, role: .readWrite, origin: "z")) == .received)
        // Une note à soi et déjà partagée peut encore l'être (pour ajouter quelqu'un).
        #expect(ShareRepository.blocker(for: received, info: ShareInfo(itemId: received.id, role: .owner), ownRow: ShareInfo(itemId: received.id, role: .owner)) == nil)

        var trashed = Note(title: "Vieille")
        trashed.deletedAt = .now
        #expect(ShareRepository.blocker(for: trashed, info: nil) == .trashed)

        // Chaque raison a une phrase en français, sans tiret ni deux-points.
        for blocker in [ShareBlocker.locked, .linkedTasks, .received, .trashed] {
            #expect(!blocker.message.contains(":") && !blocker.message.contains(" - "))
        }
        _ = services
    }

    @Test("Sans état de partage, une note est modifiable. En lecture seule, elle ne l'est pas")
    func canEdit() async throws {
        let services = try services()
        let note = Note(title: "Idée")
        try await services.notes.save(note)
        #expect(try await services.shares.canEdit(note: note.id))

        try await services.shares.save(ShareInfo(itemId: note.id, role: .readOnly, origin: "z"))
        #expect(try await services.shares.canEdit(note: note.id) == false)
        await #expect(throws: ReadOnlyError.self) { try await services.notes.save(note) }

        try await services.shares.save(ShareInfo(itemId: note.id, role: .readWrite, origin: "z"))
        try await services.notes.save(note)
    }

    @Test("Une note reçue ne va pas à la corbeille, une note à soi y va")
    func trashing() async throws {
        let services = try services()
        let received = Note(title: "Reçue")
        let own = Note(title: "À moi")
        try await services.notes.save(received)
        try await services.notes.save(own)
        try await services.shares.save(ShareInfo(itemId: received.id, role: .readWrite, origin: "z"))

        try await services.notes.trash(ids: [received.id, own.id])
        #expect(try await services.notes.note(id: received.id)?.deletedAt == nil)
        #expect(try await services.notes.note(id: own.id)?.deletedAt != nil)
    }
}
