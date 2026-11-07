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
        var writer = people
        writer[1].role = .readWrite
        try await services.shares.save(
            ShareInfo(itemId: editable.id, role: .readWrite, origin: "demo|Minglezy", shareToken: "demo-2", participants: writer)
        )
    }
}
