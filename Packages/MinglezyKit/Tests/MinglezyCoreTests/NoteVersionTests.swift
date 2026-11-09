import Foundation
import GRDB
import Testing

@testable import MinglezyCore

/// L'historique des versions des notes partagées (décision D129).
@Suite("Historique des versions")
struct NoteVersionTests {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    private func content(_ text: String, at seconds: Double, title: String = "Courses") -> NoteVersions.Content {
        NoteVersions.Content(title: title, blocks: NoteContent.encode([NoteBlock(text: text)]), at: start.addingTimeInterval(seconds))
    }

    private func versions(_ database: AppDatabase, _ noteId: UUID) throws -> [NoteVersion] {
        try database.reader.read { try NoteVersion.filter(Column("noteId") == noteId).order(Column("savedAt")).fetchAll($0) }
    }

    @Test("Le premier changement garde aussi ce qu'il y avait avant")
    func startVersion() throws {
        let database = try AppDatabase.inMemory()
        let id = UUID()
        try database.writer.write { db in
            try NoteVersions.record(
                noteId: id, content: content("Pain et lait", at: 60), personId: "bob", personName: "Bob",
                previous: content("Pain", at: 0), in: db
            )
        }
        let list = try versions(database, id)
        #expect(list.map(\.plainText) == ["Pain", "Pain et lait"])
        #expect(list.map(\.isStart) == [true, false])
        #expect(list.last?.personName == "Bob")
    }

    @Test("Une même personne à moins de dix minutes d'écart fait une seule version, une autre personne en fait une nouvelle")
    func sessions() throws {
        let database = try AppDatabase.inMemory()
        let id = UUID()
        try database.writer.write { db in
            for (text, seconds, person) in [("a", 0.0, nil), ("ab", 120.0, nil), ("abc", 400.0, nil), ("abcd", 500.0, "bob"), ("abcde", 1_200.0, "bob")]
            as [(String, Double, String?)] {
                try NoteVersions.record(noteId: id, content: content(text, at: seconds), personId: person, personName: person, previous: nil, in: db)
            }
        }
        let list = try versions(database, id)
        // « abc » finit la séance de l'utilisateur, « abcd » et « abcde » sont à plus de dix minutes d'écart.
        #expect(list.map(\.plainText) == ["abc", "abcd", "abcde"])
        #expect(list.map(\.personId) == [nil, "bob", "bob"])
    }

    @Test("Un contenu identique, vide ou chiffré n'est pas gardé")
    func skipped() throws {
        let database = try AppDatabase.inMemory()
        let id = UUID()
        try database.writer.write { db in
            try NoteVersions.record(noteId: id, content: content("Pain", at: 0), personId: nil, personName: nil, previous: nil, in: db)
            try NoteVersions.record(noteId: id, content: content("Pain", at: 900), personId: "bob", personName: "Bob", previous: nil, in: db)
            try NoteVersions.record(noteId: id, content: content("", at: 1_000, title: ""), personId: "bob", personName: nil, previous: nil, in: db)
            let sealed = NoteVersions.Content(title: "Coffre", blocks: NoteCipher.prefix + "AAAA", at: start.addingTimeInterval(2_000))
            try NoteVersions.record(noteId: id, content: sealed, personId: "bob", personName: nil, previous: nil, in: db)
        }
        #expect(try versions(database, id).count == 1)
    }

    @Test("Au-delà de cinquante versions, les plus anciennes s'effacent")
    func pruning() throws {
        let database = try AppDatabase.inMemory()
        let id = UUID()
        try database.writer.write { db in
            for index in 0..<(NoteVersions.maximumPerNote + 5) {
                try NoteVersions.record(
                    noteId: id, content: content("v\(index)", at: Double(index) * 1_000), personId: nil, personName: nil, previous: nil, in: db
                )
            }
        }
        let list = try versions(database, id)
        #expect(list.count == NoteVersions.maximumPerNote)
        #expect(list.first?.plainText == "v5")
    }

    @Test("Enregistrer une note partagée garde une version, une note à soi n'en garde pas, et la purge les efface")
    func repositoryHook() async throws {
        let services = try AppServices.inMemory()
        var shared = Note(title: "Courses")
        shared.setBlocks([NoteBlock(text: "Pain")])
        try await services.notes.save(shared)
        try await services.shares.save(ShareInfo(itemId: shared.id, role: .owner))
        var mine = Note(title: "À moi")
        mine.setBlocks([NoteBlock(text: "Secret")])
        try await services.notes.save(mine)

        let known = try #require(try await services.notes.note(id: shared.id))
        var edited = known
        edited.setBlocks([NoteBlock(text: "Pain et lait")])
        edited.updatedAt = .now
        _ = try await services.notes.saveEdited(edited, basedOn: known)
        var mineEdited = mine
        mineEdited.setBlocks([NoteBlock(text: "Secret 2")])
        try await services.notes.save(mineEdited)

        #expect(try await services.notes.versions(ofNote: shared.id).map(\.plainText) == ["Pain et lait", "Pain"])
        #expect(try await services.notes.versions(ofNote: mine.id).isEmpty)

        let sharedId = shared.id
        try await services.database.writer.write { db in _ = try Note.deleteOne(db, key: sharedId) }
        #expect(try await services.notes.versions(ofNote: shared.id).isEmpty)
    }
}
