import Foundation
import GRDB

extension AppServices {
    /// Supprime des notes (décision D113, B). Celles qui sont à l'utilisateur vont dans « Supprimées récemment », et le propriétaire
    /// d'une note partagée la supprime pour tout le monde. Celles qu'une autre personne a partagées sont quittées : elles disparaissent
    /// d'ici seulement, les autres les gardent.
    public func discardNotes(ids: [UUID]) async {
        let received =
            (try? await database.reader.read { db in
                try Set(UUID.fetchAll(db, sql: "SELECT itemId FROM shareInfo WHERE role != 'owner'"))
            }) ?? []
        let own = ids.filter { !received.contains($0) }
        if !own.isEmpty { try? await notes.trash(ids: own) }
        for id in ids where received.contains(id) {
            _ = await sharing.leave(noteId: id)
        }
    }
}
