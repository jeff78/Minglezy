import CryptoKit
import Foundation
import GRDB
import Testing

@testable import MinglezyCore

/// Ce qui est chiffré ou effacé pour de bon ne reste lisible dans aucun fichier de la base, journal compris (D180).
///
/// Ces tests lisent les octets des fichiers : une base en mémoire, comme dans les autres tests, n'a pas de journal. Le second audit
/// (`docs/AUDIT-2.md`, N1) a montré que `minglezy.sqlite-wal` gardait le texte d'une note qu'on venait de verrouiller.
@Suite("Le journal de la base")
struct DatabaseJournalTests {
    private static let secret = "zorglub4821secret"

    /// Des services sur une base dans un fichier, en mode WAL comme dans l'app.
    private func fileServices() throws -> (AppServices, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: "journal-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let pool = try DatabasePool(
            path: folder.appending(path: "minglezy.sqlite").path(percentEncoded: false),
            configuration: AppDatabase.makeConfiguration()
        )
        let services = AppServices(
            database: try AppDatabase(pool),
            attachments: AttachmentStore(directory: folder.appending(path: "Attachments", directoryHint: .isDirectory)),
            lockIterations: 1_000
        )
        return (services, folder)
    }

    /// Les fichiers de la base qui contiennent ce texte.
    private func files(in folder: URL, containing text: String) -> [String] {
        ["minglezy.sqlite", "minglezy.sqlite-wal", "minglezy.sqlite-shm"].filter { name in
            (try? Data(contentsOf: folder.appending(path: name)))?.range(of: Data(text.utf8)) != nil
        }
    }

    /// Une note en clair, enregistrée plusieurs fois comme pendant la frappe.
    private func savedSecretNote(in services: AppServices) async throws -> Note {
        var note = Note(title: "Coffre")
        for index in 0..<4 {
            note.setBlocks([NoteBlock(text: "code \(Self.secret) fin \(index)")])
            note.updatedAt = .now
            try await services.notes.save(note)
        }
        return try #require(try await services.notes.note(id: note.id))
    }

    @Test("Après le verrouillage depuis l'éditeur, le texte de la note n'est plus dans aucun fichier")
    func lockFromTheEditor() async throws {
        let (services, folder) = try fileServices()
        let stored = try await savedSecretNote(in: services)
        #expect(!files(in: folder, containing: Self.secret).isEmpty, "Le texte en clair est d'abord écrit, sinon le test ne prouve rien")

        try await services.noteLock.createPassword("un mot de passe")
        var sealed = try stored.sealed(with: try #require(services.noteLock.key))
        sealed.updatedAt = .now
        _ = try await services.notes.saveEdited(sealed, basedOn: stored)

        #expect(files(in: folder, containing: Self.secret).isEmpty)
    }

    @Test("Après un verrouillage par un enregistrement direct, le texte n'est plus dans aucun fichier")
    func lockBySave() async throws {
        let (services, folder) = try fileServices()
        let stored = try await savedSecretNote(in: services)
        try await services.noteLock.createPassword("un mot de passe")
        try await services.notes.save(try stored.sealed(with: try #require(services.noteLock.key)))
        #expect(files(in: folder, containing: Self.secret).isEmpty)
    }

    @Test("Le texte lu dans les images d'une note qu'on verrouille n'est plus dans aucun fichier")
    func lockErasesAttachmentText() async throws {
        let (services, folder) = try fileServices()
        let note = Note(title: "Factures")
        try await services.notes.save(note)
        try await services.database.writer.write { db in
            try AttachmentText(attachmentId: UUID(), noteId: note.id, text: "facture \(Self.secret)", sourceUpdatedAt: .now).save(db)
        }
        #expect(!files(in: folder, containing: Self.secret).isEmpty)

        try await services.notes.protectAttachments(ofNote: note.id, with: SymmetricKey(size: .bits256))
        #expect(files(in: folder, containing: Self.secret).isEmpty)
    }

    @Test("Après un changement de mot de passe, l'ancien trousseau n'est plus dans aucun fichier")
    func passwordChange() async throws {
        let (services, folder) = try fileServices()
        try await services.noteLock.createPassword("ancien mot de passe")
        let old = try #require(try await services.database.reader.read { try String.fetchOne($0, sql: "SELECT keys FROM noteLock") })
        #expect(!files(in: folder, containing: old).isEmpty)

        try await services.noteLock.changePassword(current: "ancien mot de passe", to: "nouveau mot de passe")
        #expect(files(in: folder, containing: old).isEmpty)
    }

    @Test("Après un effacement définitif, la note n'est plus dans aucun fichier", arguments: ["purge", "choix", "tout"])
    func permanentDeletion(path: String) async throws {
        let (services, folder) = try fileServices()
        var note = try await savedSecretNote(in: services)
        note.deletedAt = .now.addingTimeInterval(-40 * 86_400)
        try await services.notes.save(note)
        #expect(!files(in: folder, containing: Self.secret).isEmpty)

        switch path {
        case "purge": try await services.trash.purgeExpired()
        case "choix": try await services.trash.deleteNotesPermanently(ids: [note.id])
        default: try await services.trash.emptyAll()
        }
        #expect(files(in: folder, containing: Self.secret).isEmpty)
    }

    @Test("Un journal laissé par une session arrêtée est vidé à l'ouverture")
    func leftoverJournalAtOpening() async throws {
        let (services, folder) = try fileServices()
        _ = try await savedSecretNote(in: services)
        // La base telle que la laisse une app arrêtée par iOS : le journal plein, recopié ailleurs avant toute fermeture.
        let copy = FileManager.default.temporaryDirectory.appending(path: "journal-copy-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        for name in ["minglezy.sqlite", "minglezy.sqlite-wal", "minglezy.sqlite-shm"] {
            try FileManager.default.copyItem(at: folder.appending(path: name), to: copy.appending(path: name))
        }
        #expect(files(in: copy, containing: Self.secret).contains("minglezy.sqlite-wal"))

        let reopened = try AppDatabase.open(at: copy.appending(path: "minglezy.sqlite"))
        #expect(!files(in: copy, containing: Self.secret).contains("minglezy.sqlite-wal"), "Le journal est vidé")
        #expect(try await reopened.reader.read { try Note.fetchCount($0) } == 1, "Rien n'est perdu : la note est dans la base")
    }
}
