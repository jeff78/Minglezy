import Foundation
import GRDB

/// Les erreurs d'une note créée ou complétée sans ouvrir l'app, par Siri ou Raccourcis (décision D119).
public enum QuickNoteError: Error, Equatable {
    /// Rien à écrire : ni titre ni texte.
    case emptyText
    /// La note n'existe plus, ou elle est à la corbeille.
    case notFound
    /// La note est verrouillée : Siri ne la lit ni ne l'écrit (décision D94).
    case locked
}

extension NoteRepository {
    /// Les lignes d'un texte dicté ou écrit : une par bloc, sans lignes vides ni espaces autour.
    static func paragraphs(of text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Crée une note avec ce titre et ce texte, sans passer par l'éditeur. Un dossier disparu ou à la corbeille donne une note sans
    /// dossier. Dans un dossier partagé en lecture seule, elle est refusée (`ReadOnlyError`).
    @discardableResult
    public func createQuickNote(title: String = "", text: String, spaceId: UUID? = nil, now: Date = .now) async throws -> Note {
        let lines = Self.paragraphs(of: text)
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !lines.isEmpty || !cleanTitle.isEmpty else { throw QuickNoteError.emptyText }
        let folder = try await database.reader.read { db -> UUID? in
            guard let spaceId, let space = try Space.fetchOne(db, key: spaceId), space.deletedAt == nil else { return nil }
            try ShareResolver.requireEditable(try ShareResolver.info(forSpace: spaceId, in: db))
            return spaceId
        }
        var note = Note(title: cleanTitle, spaceId: folder, now: now)
        note.setBlocks(lines.map { NoteBlock(text: $0) })
        try await save(note)
        return note
    }

    /// Ajoute ce texte à la fin d'une note, un paragraphe par ligne. Refusé pour une note verrouillée (`QuickNoteError.locked`), une
    /// note introuvable ou à la corbeille, et une note en lecture seule (`ReadOnlyError`).
    @discardableResult
    public func appendQuickText(_ text: String, toNote id: UUID, now: Date = .now) async throws -> Note {
        let lines = Self.paragraphs(of: text)
        guard !lines.isEmpty else { throw QuickNoteError.emptyText }
        guard let note = try await self.note(id: id), note.deletedAt == nil else { throw QuickNoteError.notFound }
        guard !note.isLocked else { throw QuickNoteError.locked }
        var updated = note
        updated.setBlocks(note.blockList + lines.map { NoteBlock(text: $0) })
        updated.updatedAt = now
        try await save(updated)
        return updated
    }

    /// Les notes où Siri peut écrire : vivantes, non verrouillées, qu'on peut modifier, avec un titre qui contient `query`.
    public func quickNoteTargets(matching query: String) async throws -> [NoteLinkCandidate] {
        let candidates = try await linkCandidates(matching: query, excluding: nil)
        return try await database.reader.read { db in
            try candidates.filter { try ShareResolver.info(forNote: $0.id, in: db)?.canEdit ?? true }
        }
    }
}

extension SpaceRepository {
    /// Les dossiers où Siri peut créer une note : vivants, qu'on peut modifier, par nom, avec un nom qui contient `query`.
    public func quickFolders(matching query: String = "") async throws -> [(id: UUID, name: String)] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await database.reader.read { db in
            try Space.filter(Column("deletedAt") == nil).order(Column("name")).fetchAll(db)
                .filter { trimmed.isEmpty || $0.name.localizedStandardContains(trimmed) }
                .filter { try ShareResolver.info(forSpace: $0.id, in: db)?.canEdit ?? true }
                .map { ($0.id, $0.name) }
        }
    }

    /// Les dossiers qui portent ces identifiants, pour que Siri retrouve un choix déjà fait.
    public func quickFolders(ids: [UUID]) async throws -> [(id: UUID, name: String)] {
        try await database.reader.read { db in
            try Space.filter(ids.contains(Column("id"))).filter(Column("deletedAt") == nil).fetchAll(db).map { ($0.id, $0.name) }
        }
    }
}
