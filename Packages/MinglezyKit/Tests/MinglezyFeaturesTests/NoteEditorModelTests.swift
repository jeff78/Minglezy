import Foundation
import Testing

@testable import MinglezyCore
@testable import MinglezyFeatures

/// L'enregistrement automatique d'une note : rien n'est perdu, et l'éditeur ne prend jamais ses propres
/// enregistrements pour une modification venue d'ailleurs.
@MainActor
@Suite("Enregistrement automatique de l'éditeur de notes")
struct NoteEditorModelTests {
    private func makeModel(_ services: AppServices) -> NoteEditorModel {
        NoteEditorModel(note: Note(), notes: services.notes, spaces: services.spaces, isNew: true)
    }

    /// Ce que fait l'écran à chaque frappe : le titre change, puis le contenu est relu avant d'être enregistré.
    private func type(_ title: String, in model: NoteEditorModel) {
        model.title = title
        model.captureContent()
    }

    @Test("Annuler l'attente d'un enregistrement, comme en fermant l'écran, n'annule jamais l'écriture")
    func cancelledWaitStillWrites() async throws {
        let services = try AppServices.inMemory()
        let model = makeModel(services)
        type("À ne pas perdre", in: model)

        // GRDB abandonne une écriture lancée dans une tâche annulée : c'est ce qui perdait la dernière frappe.
        let waiting = Task { await model.flush() }
        waiting.cancel()
        await waiting.value

        #expect(try await services.notes.note(id: model.noteId)?.title == "À ne pas perdre")
    }

    @Test("Deux enregistrements qui se chevauchent ne créent jamais de copie en conflit")
    func overlappingSavesNeverConflict() async throws {
        let services = try AppServices.inMemory()
        let model = makeModel(services)
        type("Premier jet", in: model)
        await model.flush()

        type("Deuxième jet", in: model)
        let first = Task { await model.flush() }
        await Task.yield()
        type("Troisième jet", in: model)
        await model.flush()
        await first.value

        let notes = try await services.database.reader.read { try Note.fetchAll($0) }
        #expect(notes.count == 1)
        #expect(notes.first?.title == "Troisième jet")
    }

    @Test("Fermer la note pendant un enregistrement garde la dernière frappe, sans copie")
    func closingDuringASaveKeepsTheLastEdit() async throws {
        let services = try AppServices.inMemory()
        let model = makeModel(services)
        type("Premier jet", in: model)
        await model.flush()
        let id = model.noteId

        type("Avant-dernier mot", in: model)
        let inFlight = Task { await model.flush() }
        await Task.yield()
        type("Dernier mot", in: model)
        await model.finish()
        await inFlight.value

        #expect(model.noteId == id)
        #expect(try await services.notes.note(id: id)?.title == "Dernier mot")
    }

    @Test("Un favori posé sur un autre appareil pendant l'édition reste affiché et enregistré")
    func externalFavoriteIsAdopted() async throws {
        let services = try AppServices.inMemory()
        let model = makeModel(services)
        type("Courses", in: model)
        await model.flush()
        let stored = try #require(try await services.notes.note(id: model.noteId))
        try await services.notes.setFavorite(true, id: stored.id, now: stored.updatedAt.addingTimeInterval(60))

        type("Courses du samedi", in: model)
        await model.flush()

        #expect(model.isFavorite)
        #expect(try await services.notes.note(id: model.noteId)?.isFavorite == true)
    }

    @Test("Après une copie en conflit, la copie garde son titre aux enregistrements suivants")
    func conflictCopyKeepsItsTitle() async throws {
        let services = try AppServices.inMemory()
        let model = makeModel(services)
        type("Courses", in: model)
        await model.flush()
        let originalId = model.noteId

        // La synchronisation écrit un autre contenu pendant que la note est ouverte.
        var remote = try #require(try await services.notes.note(id: originalId))
        remote.setBlocks([NoteBlock(text: "Écrit sur l'autre iPhone")])
        remote.updatedAt = remote.updatedAt.addingTimeInterval(60)
        try await services.notes.save(remote)

        type("Courses du samedi", in: model)
        await model.flush()
        #expect(model.noteId != originalId)
        #expect(model.title == "Courses du samedi (copie en conflit)")

        model.captureContent()
        await model.flush()
        #expect(try await services.notes.note(id: model.noteId)?.title == "Courses du samedi (copie en conflit)")
        #expect(try await services.notes.note(id: originalId)?.plainText == "Écrit sur l'autre iPhone")
    }

    @Test("Supprimer une note neuve pendant son premier enregistrement l'envoie bien à la corbeille")
    func deletingDuringTheFirstSave() async throws {
        let services = try AppServices.inMemory()
        let model = makeModel(services)
        type("Brouillon", in: model)

        let firstSave = Task { await model.flush() }
        await Task.yield()
        await model.delete()
        await firstSave.value

        let stored = try await services.notes.note(id: model.noteId)
        #expect(stored == nil || stored?.deletedAt != nil)
    }
}
