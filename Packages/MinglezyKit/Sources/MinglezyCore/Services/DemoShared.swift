#if DEBUG
import Foundation

extension DemoData {
    /// Deux notes reçues d'une autre personne (`-demo-shared`), l'une en lecture seule et l'autre modifiable, pour voir à l'écran
    /// ce que donne un partage sans deux comptes iCloud (décision D113). Jamais chez un utilisateur (décision D47).
    public static func installShared(into services: AppServices, now: Date = .now) async throws {
        let people = [
            SharedPerson(id: "camille", name: "Camille", role: .owner),
            SharedPerson(id: "moi", name: "Moi", role: .readOnly, isCurrentUser: true),
        ]

        var readOnly = Note(title: "Menu du week-end", now: now)
        readOnly.setBlocks([NoteBlock(kind: .paragraph, text: "Samedi, risotto aux champignons. Dimanche, tarte aux pommes.")])
        var editable = Note(title: "Liste de courses partagée", now: now.addingTimeInterval(-60))
        editable.setBlocks([NoteBlock(kind: .bullet, text: "Pain"), NoteBlock(kind: .bullet, text: "Lait")])
        try await services.notes.save(readOnly)
        try await services.notes.save(editable)

        try await services.shares.save(
            ShareInfo(itemId: readOnly.id, role: .readOnly, origin: "demo|Minglezy", shareToken: "demo-1", participants: people)
        )
        // Camille a modifié le premier texte : il est surligné tant qu'on ne l'a pas vu.
        let change = ShareActivity(
            itemId: readOnly.id, itemKind: "note", rootId: readOnly.id, personId: "camille", personName: "Camille", action: .edited,
            title: "Menu du week-end", at: now.addingTimeInterval(-300),
            highlights: ["Samedi, risotto aux champignons. Dimanche, tarte aux pommes."])
        try await services.database.writer.write { db in try change.insert(db) }
        var writer = people
        writer[1].role = .readWrite
        try await services.shares.save(
            ShareInfo(itemId: editable.id, role: .readWrite, origin: "demo|Minglezy", shareToken: "demo-2", participants: writer)
        )
    }

    /// Un dossier reçu avec une note et une tâche (`-demo-shared-folder`), en lecture seule.
    public static func installSharedFolder(into services: AppServices, now: Date = .now) async throws {
        let people = [
            SharedPerson(id: "camille", name: "Camille", role: .owner),
            SharedPerson(id: "moi", name: "Moi", role: .readOnly, isCurrentUser: true),
        ]
        let folder = Space(name: "Voyage en Sicile", now: now)
        var note = Note(title: "Itinéraire", spaceId: folder.id, now: now)
        note.setBlocks([NoteBlock(kind: .paragraph, text: "Palerme, puis Cefalù.")])
        let task = TaskItem(title: "Réserver les billets", spaceId: folder.id, now: now)
        try await services.spaces.save(folder)
        try await services.notes.save(note)
        try await services.tasks.save(task)
        try await services.shares.save(
            ShareInfo(
                itemId: folder.id, kind: ShareInfo.spaceKind, role: .readOnly, origin: "demo|Minglezy", shareToken: "demo-folder",
                participants: people)
        )
    }
}
#endif
