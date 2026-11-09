import AVFoundation
import CryptoKit
import Foundation
import Testing

@testable import MinglezyCore

/// Les transcriptions des sons (décision D119).
@Suite("Transcriptions")
struct TranscriptTests {
    /// Une note qui contient un son (le fichier n'a pas besoin d'être un vrai son : la transcription est un texte à part).
    private func noteWithAudio(_ services: AppServices, title: String = "Réunion") async throws -> (note: Note, audioId: UUID) {
        var note = Note(title: title)
        try await services.notes.save(note)
        let source = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        try Data("pas un vrai son".utf8).write(to: source)
        let imported = try #require(
            try await services.notes.addAttachment(fileAt: source, name: "Mémo.m4a", noteId: note.id, move: true)
        )
        note.setBlocks([NoteBlock(kind: .audio, text: "Mémo.m4a", attachmentId: imported.id)])
        try await services.notes.save(note)
        return (note, imported.id)
    }

    @Test("Une transcription se garde, se relit, se remplace et s'efface")
    func saveReadDelete() async throws {
        let services = try AppServices.inMemory()
        let (_, audioId) = try await noteWithAudio(services)
        #expect(try await services.notes.transcript(attachmentId: audioId) == nil)

        try await services.notes.saveTranscript("  Bonjour à tous.  ", attachmentId: audioId)
        #expect(try await services.notes.transcript(attachmentId: audioId) == "Bonjour à tous.")

        try await services.notes.saveTranscript("Nouvelle version", attachmentId: audioId)
        #expect(try await services.notes.transcript(attachmentId: audioId) == "Nouvelle version")

        try await services.notes.deleteTranscript(attachmentId: audioId)
        #expect(try await services.notes.transcript(attachmentId: audioId) == nil)
    }

    @Test("Le texte transcrit se cherche aussi sans Plus : seules les images et les PDF sont réservés (D127)")
    func transcriptSearchIsFree() async throws {
        let services = try AppServices.inMemory()
        let (note, audioId) = try await noteWithAudio(services)
        try await services.notes.saveTranscript("Le budget du troisième trimestre est validé", attachmentId: audioId)

        let results = try await services.search.search("trimestre", includingMediaText: false)
        #expect(results.map(\.id) == [note.id])
        #expect(results.first?.foundIn == .recording)
    }

    @Test("Le texte transcrit fait trouver la note, avec « Dans un enregistrement »")
    func searchFindsTheNote() async throws {
        let services = try AppServices.inMemory()
        let (note, audioId) = try await noteWithAudio(services)
        try await services.notes.saveTranscript("Le budget du troisième trimestre est validé", attachmentId: audioId)

        let results = try await services.search.search("trimestre")
        #expect(results.map(\.id) == [note.id])
        #expect(results.first?.foundIn == .recording)

        // Effacée, la transcription ne fait plus trouver la note.
        try await services.notes.deleteTranscript(attachmentId: audioId)
        #expect(try await services.search.search("trimestre").isEmpty)
    }

    @Test("Retirer le son de la note, ou la mettre à la corbeille, cache sa transcription de la recherche")
    func searchHidesRemovedSounds() async throws {
        let services = try AppServices.inMemory()
        var (note, audioId) = try await noteWithAudio(services)
        try await services.notes.saveTranscript("Rendez-vous chez le notaire", attachmentId: audioId)
        #expect(try await services.search.search("notaire").count == 1)

        note.setBlocks([NoteBlock(text: "Plus de son")])
        try await services.notes.save(note)
        #expect(try await services.search.search("notaire").isEmpty)

        note.setBlocks([NoteBlock(kind: .audio, text: "Mémo.m4a", attachmentId: audioId)])
        try await services.notes.save(note)
        #expect(try await services.search.search("notaire").count == 1)
        try await services.notes.trash(id: note.id)
        #expect(try await services.search.search("notaire").isEmpty)
    }

    @Test("Une note verrouillée ou un son disparu refuse la transcription")
    func refusals() async throws {
        let services = try AppServices.inMemory()
        await #expect(throws: QuickNoteError.notFound) { try await services.notes.saveTranscript("x", attachmentId: UUID()) }

        let (note, audioId) = try await noteWithAudio(services)
        let sealed = try note.sealed(with: SymmetricKey(size: .bits256))
        try await services.notes.save(sealed)
        await #expect(throws: QuickNoteError.locked) { try await services.notes.saveTranscript("secret", attachmentId: audioId) }
        #expect(try await services.notes.transcript(attachmentId: audioId) == nil)
    }

    @Test("Les morceaux rendus par le moteur sont mis bout à bout, sans espaces en trop")
    func joiningPieces() {
        #expect(SystemAudioTranscriber.joined([" Bonjour. ", "", "Comment vas-tu ?\n", "  "]) == "Bonjour. Comment vas-tu ?")
        #expect(SystemAudioTranscriber.joined([]) == "")
    }

    @Test("Le faux moteur rend son texte, ou son erreur")
    func fakeTranscriber() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "x.m4a")
        let fine = FakeAudioTranscriber(result: .success("Salut"))
        #expect(try await fine.transcribe(fileAt: url, locale: Locale(identifier: "fr-FR")) == "Salut")
        let broken = FakeAudioTranscriber(result: .failure(.unreadableFile))
        let french = Locale(identifier: "fr-FR")
        await #expect(throws: TranscriptionError.unreadableFile) { try await broken.transcribe(fileAt: url, locale: french) }
    }
}
