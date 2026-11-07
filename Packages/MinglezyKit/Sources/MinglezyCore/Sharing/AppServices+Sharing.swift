import Foundation
import GRDB

extension AppServices {
    /// Supprime des notes (décision D113, B). Celles qui sont à l'utilisateur vont dans « Supprimées récemment », et le propriétaire
    /// d'une note partagée la supprime pour tout le monde. Une note qu'une autre personne a partagée est quittée : elle disparaît
    /// d'ici seulement, les autres la gardent. Dans un dossier partagé, on supprime ce qu'on a le droit de modifier.
    public func discardNotes(ids: [UUID]) async {
        let modes = await removalModes(ids) { db, id in ShareResolver.removalOfNote(try ShareResolver.info(forNote: id, in: db)) }
        let trash = ids.filter { modes[$0] == .trash }
        if !trash.isEmpty { try? await notes.trash(ids: trash) }
        for id in ids where modes[id] == .leave {
            _ = await sharing.leave(noteId: id)
        }
    }

    /// Supprime des dossiers. Un dossier reçu se quitte, un sous-dossier d'un dossier partagé reste au propriétaire.
    public func discardSpaces(ids: [UUID]) async {
        let modes = await removalModes(ids) { db, id in ShareResolver.removalOfSpace(id: id, try ShareResolver.info(forSpace: id, in: db)) }
        let trash = ids.filter { modes[$0] == .trash }
        if !trash.isEmpty { try? await spaces.trash(ids: trash) }
        for id in ids where modes[id] == .leave {
            _ = await sharing.leave(spaceId: id)
        }
    }

    private func removalModes(_ ids: [UUID], _ mode: @escaping @Sendable (Database, UUID) throws -> RemovalMode) async -> [UUID: RemovalMode] {
        (try? await database.reader.read { db in
            var modes: [UUID: RemovalMode] = [:]
            for id in ids { modes[id] = try mode(db, id) }
            return modes
        }) ?? [:]
    }
}
