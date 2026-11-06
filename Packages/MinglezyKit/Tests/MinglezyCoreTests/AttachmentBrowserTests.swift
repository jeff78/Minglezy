import Foundation
import Testing

@testable import MinglezyCore

private let now = Date(timeIntervalSince1970: 1_790_000_000)

@Suite("Retrouver les pièces jointes")
struct AttachmentBrowserTests {
    @Test("Chaque genre de pièce jointe a sa rubrique, le texte et les tableaux n'en ont pas")
    func groups() {
        #expect(AttachmentGroup(kind: .image) == .media)
        #expect(AttachmentGroup(kind: .video) == .media)
        #expect(AttachmentGroup(kind: .drawing) == .drawings)
        #expect(AttachmentGroup(kind: .file) == .documents)
        #expect(AttachmentGroup(kind: .audio) == .audio)
        #expect(AttachmentGroup(kind: .link) == .links)
        #expect(AttachmentGroup(kind: .place) == .places)
        #expect(AttachmentGroup(kind: .paragraph) == nil)
        #expect(AttachmentGroup(kind: .table) == nil)
        // Tout genre qui est une pièce jointe doit avoir une rubrique.
        #expect(NoteBlock.Kind.attachmentKinds.allSatisfy { AttachmentGroup(kind: $0) != nil })
    }

    @Test("Les pièces jointes de toutes les notes vivantes, les plus récentes d'abord")
    func listsAllLiveAttachments() async throws {
        let services = try AppServices.inMemory()
        let photo = UUID(), pdf = UUID(), sound = UUID()

        var old = Note(title: "Vacances", now: now)
        old.setBlocks([
            NoteBlock(kind: .paragraph, text: "Photos"),
            NoteBlock(kind: .image, attachmentId: photo),
            NoteBlock(kind: .link, text: "Le site", url: "https://exemple.fr"),
            NoteBlock(kind: .place, text: "Athènes", latitude: 37.98, longitude: 23.72),
        ])
        var recent = Note(title: "Dossier", now: now.addingTimeInterval(100))
        recent.setBlocks([
            NoteBlock(kind: .file, text: "contrat.pdf", attachmentId: pdf),
            NoteBlock(kind: .audio, text: "Mémo", attachmentId: sound),
        ])
        var trashed = Note(title: "Poubelle", now: now)
        trashed.setBlocks([NoteBlock(kind: .image, attachmentId: UUID())])
        trashed.deletedAt = now
        var text = Note(title: "Texte seul", now: now)
        text.setBlocks([NoteBlock(kind: .paragraph, text: "Rien de joint"), NoteBlock.table()])
        for note in [old, recent, trashed, text] { try await services.notes.save(note) }

        let entries = try await services.database.reader.read { db in try AttachmentEntry.all(db) }

        #expect(entries.map(\.group) == [.documents, .audio, .media, .links, .places])
        #expect(entries.map(\.noteTitle) == ["Dossier", "Dossier", "Vacances", "Vacances", "Vacances"])
        #expect(entries.first?.name == "contrat.pdf")
        #expect(entries.first?.attachmentId == pdf)
        let link = try #require(entries.first { $0.group == .links })
        #expect(link.url == "https://exemple.fr" && link.attachmentId == nil)
        #expect(Set(entries.map(\.id)).count == entries.count, "Les identifiants sont tous différents")
    }

    @Test("Une note qui reçoit une pièce jointe passe dans le filtre « avec des pièces jointes »")
    func listItemFlag() async throws {
        let services = try AppServices.inMemory()
        var withFile = Note(title: "Avec", now: now)
        withFile.setBlocks([NoteBlock(kind: .file, text: "a.pdf", attachmentId: UUID())])
        var withLink = Note(title: "Lien", now: now)
        withLink.setBlocks([NoteBlock(kind: .link, text: "x", url: "https://a.fr")])
        var plain = Note(title: "Sans", now: now)
        plain.setBlocks([NoteBlock(kind: .paragraph, text: "texte")])
        for note in [withFile, withLink, plain] { try await services.notes.save(note) }

        let items = try await services.database.reader.read { db in try NoteListItem.fetchAll(db, sql: NoteListItem.query) }
        var filter = NoteFilter()
        filter.hasAttachments = true
        let kept = filter.apply(to: items, tree: SpaceTree())
        #expect(Set(kept.map(\.title)) == ["Avec", "Lien"])
        #expect(filter.activeCount == 1)
    }

    @Test("Le critère s'enregistre, et un dossier intelligent d'avant l'ignore")
    func filterCoding() throws {
        var filter = NoteFilter()
        filter.hasAttachments = true
        #expect(NoteFilter(json: filter.json) == filter)
        #expect(NoteFilter(json: "{}").hasAttachments == false)
    }
}
