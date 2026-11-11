import Foundation
import GRDB

/// Une version d'une note partagée, gardée sur cet appareil (décision D129).
///
/// L'historique se construit à partir de ce que l'appareil voit : ce que l'utilisateur écrit et ce qui arrive des autres personnes.
/// Il commence donc au jour où la note est partagée ici. Les modifications d'une même personne à moins de dix minutes d'écart forment
/// une seule version, celle de la fin de la séance. Il ne voyage jamais vers iCloud.
public struct NoteVersion: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: UUID
    public var noteId: UUID
    public var title: String
    /// Le JSON des blocs de la note à ce moment-là.
    public var blocks: String
    /// La personne qui a écrit cette version, `nil` pour l'utilisateur lui-même.
    public var personId: String?
    /// Son nom au moment de la version : il reste lisible si elle quitte le partage.
    public var personName: String?
    public var savedAt: Date
    /// La note telle qu'elle était avant le premier changement vu ici. On ne sait pas qui l'a écrite.
    public var isStart: Bool

    public init(
        id: UUID = UUID(),
        noteId: UUID,
        title: String,
        blocks: String,
        personId: String? = nil,
        personName: String? = nil,
        savedAt: Date,
        isStart: Bool = false
    ) {
        self.id = id
        self.noteId = noteId
        self.title = title
        self.blocks = blocks
        self.personId = personId
        self.personName = personName
        self.savedAt = savedAt
        self.isStart = isStart
    }

    public var blockList: [NoteBlock] { NoteContent.decode(blocks) }

    public var plainText: String { NoteContent.plainText(of: blockList) }
}

extension NoteVersion: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "noteVersion"
}

/// Garder les versions des notes partagées (décision D129).
public enum NoteVersions {
    /// Deux modifications d'une même personne à moins de dix minutes d'écart font une seule version.
    public static let sessionLength: TimeInterval = 600
    /// Les versions gardées par note, les plus récentes. Au-delà, les plus anciennes sont effacées.
    public static let maximumPerNote = 50

    /// Le contenu d'une note à un moment donné.
    public struct Content: Sendable, Equatable {
        public var title: String
        public var blocks: String
        public var at: Date

        public init(title: String, blocks: String, at: Date) {
            self.title = title
            self.blocks = blocks
            self.at = at
        }

        init(_ note: Note) {
            self.init(title: note.title, blocks: note.blocks, at: note.updatedAt)
        }

        var isBlank: Bool {
            title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && NoteContent.decode(blocks).allSatisfy {
                $0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.attachmentId == nil
            }
        }
    }

    /// L'utilisateur vient d'enregistrer cette note. Une version est gardée si elle est partagée.
    static func noteSaved(_ note: Note, previous: Note?, in db: Database) throws {
        guard try ShareResolver.info(forNote: note.id, in: db) != nil else { return }
        try record(
            noteId: note.id,
            content: Content(note),
            personId: nil,
            personName: nil,
            previous: previous.map(Content.init),
            in: db
        )
    }

    /// Garde la version `content` de la note. `previous` est le contenu d'avant ce changement : s'il n'y a encore aucune version,
    /// il est gardé d'abord, pour qu'on puisse revenir à ce qu'il y avait avant.
    public static func record(
        noteId: UUID,
        content: Content,
        personId: String?,
        personName: String?,
        previous: Content?,
        in db: Database
    ) throws {
        // Une note verrouillée ne se partage pas (D113), et son contenu ne doit jamais être gardé en clair.
        guard !NoteCipher.isSealed(content.blocks), !content.isBlank else { return }
        var last = try NoteVersion.filter(Column("noteId") == noteId).order(Column("savedAt").desc).fetchOne(db)
        if last == nil, let previous, !previous.isBlank, !NoteCipher.isSealed(previous.blocks),
            previous.title != content.title || previous.blocks != content.blocks
        {
            let start = NoteVersion(
                noteId: noteId, title: previous.title, blocks: previous.blocks, savedAt: min(previous.at, content.at), isStart: true
            )
            try start.insert(db)
            last = start
        }
        if let last, last.title == content.title, last.blocks == content.blocks { return }
        // Une version remise (D129) ne remplace jamais la dernière, même dans la même séance : ce qu'il y avait juste avant la
        // remise doit rester dans l'historique (D147).
        let isRestore = try last.map { last in
            try NoteVersion.filter(
                Column("noteId") == noteId && Column("id") != last.id && Column("title") == content.title
                    && Column("blocks") == content.blocks
            ).fetchCount(db) > 0
        } ?? false
        if var last, !isRestore, !last.isStart, last.personId == personId, content.at >= last.savedAt,
            content.at.timeIntervalSince(last.savedAt) < sessionLength
        {
            last.title = content.title
            last.blocks = content.blocks
            last.savedAt = content.at
            if let personName { last.personName = personName }
            try last.update(db)
        } else {
            try NoteVersion(
                noteId: noteId, title: content.title, blocks: content.blocks, personId: personId, personName: personName,
                savedAt: content.at
            ).insert(db)
        }
        try db.execute(
            sql: """
                DELETE FROM noteVersion WHERE noteId = ? AND id NOT IN (
                    SELECT id FROM noteVersion WHERE noteId = ? ORDER BY savedAt DESC LIMIT ?
                )
                """,
            arguments: [noteId, noteId, maximumPerNote]
        )
    }
}

extension NoteRepository {
    /// Les versions gardées de la note, la plus récente d'abord (D129).
    public func versions(ofNote id: UUID) async throws -> [NoteVersion] {
        try await database.reader.read { db in
            try NoteVersion.filter(Column("noteId") == id).order(Column("savedAt").desc).fetchAll(db)
        }
    }

    /// Suit les versions de la note, la plus récente d'abord.
    public func observeVersions(ofNote id: UUID) -> AsyncValueObservation<[NoteVersion]> {
        ValueObservation
            .tracking { db in try NoteVersion.filter(Column("noteId") == id).order(Column("savedAt").desc).fetchAll(db) }
            .removeDuplicates()
            .values(in: database.reader)
    }
}
