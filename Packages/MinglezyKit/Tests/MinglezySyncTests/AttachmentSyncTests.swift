import Foundation
import GRDB
import Testing

@testable import MinglezyCore
@testable import MinglezySync

private func temporaryFile(_ content: Data, named name: String) throws -> URL {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: name)
    try content.write(to: url)
    return url
}

@Suite("Synchronisation des pièces jointes")
struct AttachmentSyncTests {
    @Test("Un PDF, un son et une vidéo arrivent sur l'autre appareil avec leur extension et leur contenu")
    func filesTravelWithTheirExtension() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let note = Note(title: "Dossier")
        let pdf = try #require(try await phone.services.notes.addAttachment(fileAt: try temporaryFile(Data("%PDF".utf8), named: "a.pdf"), noteId: note.id))
        let sound = try #require(try await phone.services.notes.addAttachment(fileAt: try temporaryFile(Data("son".utf8), named: "b.m4a"), noteId: note.id))
        let movie = try #require(try await phone.services.notes.addAttachment(fileAt: try temporaryFile(Data("film".utf8), named: "c.mov"), noteId: note.id))
        var saved = note
        saved.setBlocks([pdf.block, sound.block, movie.block, NoteBlock(kind: .link, text: "Site", url: "https://exemple.fr")])
        try await phone.services.notes.save(saved)
        try await phone.sync(with: cloud)

        let tablet = try FakeDevice("Autre iPhone")
        try await tablet.sync(with: cloud)

        for (imported, content, ext) in [(pdf, "%PDF", "pdf"), (sound, "son", "m4a"), (movie, "film", "mov")] {
            #expect(tablet.attachments.fileName(for: imported.id) == "\(imported.id.uuidString).\(ext)")
            #expect(tablet.attachments.data(for: imported.id) == Data(content.utf8))
            let record = try #require(try await tablet.database.reader.read { try Attachment.fetchOne($0, key: imported.id) })
            #expect(record.localFileName == "\(imported.id.uuidString).\(ext)")
        }
        #expect(try await tablet.note(note.id)?.blockList == saved.blockList)
        #expect(try await tablet.pending().isEmpty)
    }

    @Test("Un fichier trop gros pour iCloud reste sur l'iPhone, sa fiche voyage seule")
    func oversizeFileStaysLocal() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let note = Note(title: "Gros")
        // Un fichier creux : il annonce plus de 100 Mo sans les écrire pour de bon.
        let source = try temporaryFile(Data("début".utf8), named: "enorme.mov")
        let handle = try FileHandle(forWritingTo: source)
        try handle.truncate(atOffset: UInt64(AttachmentLimits.maximumSyncBytes) + 1)
        try handle.close()
        let imported = try #require(try await phone.services.notes.addAttachment(fileAt: source, noteId: note.id))
        var saved = note
        saved.setBlocks([imported.block])
        try await phone.services.notes.save(saved)

        try await phone.sync(with: cloud)
        #expect(try await phone.pending().isEmpty)

        let other = try FakeDevice("Autre")
        try await other.sync(with: cloud)
        // La note et la fiche de la pièce jointe sont là, pas le fichier.
        #expect(try await other.note(note.id)?.blockList.first?.attachmentId == imported.id)
        let record = try await other.database.reader.read { try Attachment.fetchOne($0, key: imported.id) }
        #expect(record?.localFileName == "\(imported.id.uuidString).mov")
        #expect(!other.attachments.fileExists(id: imported.id))
        // Et celui qui l'a ajouté l'a toujours.
        #expect(phone.attachments.fileExists(id: imported.id))
    }

    @Test("Un fichier exactement à la limite voyage")
    func fileAtTheLimitTravels() async throws {
        let cloud = FakeCloud()
        let phone = try FakeDevice("iPhone")
        let note = Note(title: "Pile à la limite")
        let source = try temporaryFile(Data("début".utf8), named: "limite.mov")
        let handle = try FileHandle(forWritingTo: source)
        try handle.truncate(atOffset: UInt64(AttachmentLimits.maximumSyncBytes))
        try handle.close()
        let imported = try #require(try await phone.services.notes.addAttachment(fileAt: source, noteId: note.id))
        var saved = note
        saved.setBlocks([imported.block])
        try await phone.services.notes.save(saved)
        try await phone.sync(with: cloud)

        let other = try FakeDevice("Autre")
        try await other.sync(with: cloud)

        #expect(other.attachments.byteCount(for: imported.id) == AttachmentLimits.maximumSyncBytes)
    }

    @Test("Un nom de fichier venu d'un autre appareil ne sort jamais du dossier des pièces jointes")
    func hostileFileNameIsContained() async throws {
        let device = try FakeDevice("iPhone")
        let id = UUID()
        let asset = try temporaryFile(Data("piège".utf8), named: "asset")
        var attachment = Attachment(id: id, noteId: UUID(), localFileName: "x.jpg", mimeType: "image/jpeg")
        var fields = SyncCodec.fields(of: attachment)
        fields["localFileName"] = .text("../../../../etc/passwd")
        attachment.localFileName = "ignoré"

        try await device.store.apply(saves: [SyncRecord(key: RecordKey(.attachment, id), fields: fields, assetURL: asset)])

        #expect(device.attachments.fileName(for: id) == "\(id.uuidString).jpg")
        let entries = try FileManager.default.contentsOfDirectory(atPath: device.attachments.directory.path())
        #expect(entries == ["\(id.uuidString).jpg"])
        let record = try #require(try await device.database.reader.read { try Attachment.fetchOne($0, key: id) })
        #expect(record.localFileName == "\(id.uuidString).jpg")
    }

    @Test("Une fiche reçue d'une version plus ancienne, sans nom de fichier, reste lisible")
    func recordWithoutFileNameStillWorks() async throws {
        let device = try FakeDevice("iPhone")
        let id = UUID()
        let asset = try temporaryFile(sampleJPEG(), named: "asset")
        let attachment = Attachment(id: id, noteId: UUID(), localFileName: "x.jpg", mimeType: "image/jpeg")
        var fields = SyncCodec.fields(of: attachment)
        fields["localFileName"] = nil

        try await device.store.apply(saves: [SyncRecord(key: RecordKey(.attachment, id), fields: fields, assetURL: asset)])

        #expect(device.attachments.data(for: id) == sampleJPEG())
        #expect(device.attachments.fileName(for: id).hasSuffix(".jpg"))
    }

    @Test("Le nom du fichier fait l'aller-retour vers CloudKit")
    func fileNameRoundTrip() throws {
        let attachment = Attachment(noteId: UUID(), localFileName: "\(UUID().uuidString).pdf", mimeType: "application/pdf")
        let record = SyncRecord(key: RecordKey(.attachment, attachment.id), fields: SyncCodec.fields(of: attachment))
        let back = try #require(CloudKitMapping.syncRecord(from: CloudKitMapping.record(from: record)))
        #expect(back.fields == record.fields)
        #expect(back.fields.text("localFileName") == attachment.localFileName)
    }
}
