import Foundation
import QuickLook
import Testing

@testable import MinglezyCore
@testable import MinglezyFeatures

@Suite("Annotation d'un PDF")
struct PDFAnnotationTests {
    @Test("Le nom de la copie de travail est sûr et finit par .pdf", arguments: [
        ("Contrat de location.pdf", "Contrat de location.pdf"),
        ("Contrat.PDF", "Contrat.pdf"),
        ("facture", "facture.pdf"),
        ("a/b:c\\d.pdf", "a-b-c-d.pdf"),
        // Les points de tête sont retirés : le nom ne peut pas être celui d'un fichier caché.
        ("../../secret", "-..-secret.pdf"),
        ("", "Document.pdf"),
        ("   ", "Document.pdf"),
        ("...", "Document.pdf"),
    ])
    func fileName(name: String, expected: String) {
        #expect(PDFAnnotationSession.fileName(from: name) == expected)
    }

    @Test("La copie de travail est une copie : le fichier de la note n'est pas touché, et le ménage l'efface")
    func workingCopy() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let store = AttachmentStore(directory: directory)
        let id = UUID()
        try store.write(Data("%PDF-original".utf8), id: id, fileExtension: "pdf")

        let session = try #require(PDFAnnotationSession.make(attachmentId: id, name: "Plan", store: store))
        #expect(session.url.lastPathComponent == "Plan.pdf")
        #expect(try Data(contentsOf: session.url) == Data("%PDF-original".utf8))
        try Data("annoté".utf8).write(to: session.url)
        #expect(store.data(for: id) == Data("%PDF-original".utf8))

        session.cleanUp()
        #expect(!FileManager.default.fileExists(atPath: session.url.path()))
        #expect(!FileManager.default.fileExists(atPath: session.url.deletingLastPathComponent().path()))
    }

    @Test("Sans fichier, il n'y a pas de copie de travail")
    func missingFile() {
        let store = AttachmentStore(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        #expect(PDFAnnotationSession.make(attachmentId: UUID(), name: "Plan", store: store) == nil)
    }
}

/// Le résultat d'un rappel, relevé sur le fil principal.
@MainActor
private final class Reports {
    var results: [Bool] = []
    var wasOnMainThread: [Bool] = []
}

@Suite("Rappels du Markup")
struct PDFAnnotationCallbackTests {
    private func makeSession(contents: String = "annoté") throws -> (AttachmentStore, UUID, PDFAnnotationSession) {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let store = AttachmentStore(directory: directory)
        let id = UUID()
        try store.write(Data("avant".utf8), id: id, fileExtension: "pdf")
        let session = try #require(PDFAnnotationSession.make(attachmentId: id, name: "Plan", store: store))
        try Data(contents.utf8).write(to: session.url)
        return (store, id, session)
    }

    /// Appelle le rappel du système depuis un fil d'arrière-plan, comme le fait QuickLook : une version liée au fil
    /// principal plantait ici (`EXC_BREAKPOINT`, constaté sur iPhone).
    private func callFromBackgroundThread(_ delegate: any QLPreviewControllerDelegate, item: NSURL) async {
        nonisolated(unsafe) let controller = await MainActor.run { QLPreviewController() }
        nonisolated(unsafe) let unsafeItem = item
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                delegate.previewController?(controller, didUpdateContentsOf: unsafeItem)
                continuation.resume()
            }
        }
    }

    @Test("Le système peut enregistrer les annotations depuis un autre fil que le principal")
    func updateFromBackgroundThread() async throws {
        let (store, id, session) = try makeSession()
        let reports = await MainActor.run { Reports() }
        let coordinator = PDFAnnotationView.Coordinator(session: session, store: store) { succeeded in
            reports.results.append(succeeded)
            reports.wasOnMainThread.append(Thread.isMainThread)
        }

        await callFromBackgroundThread(coordinator, item: session.url as NSURL)

        // Le fichier de la note est déjà remplacé quand le rappel revient.
        #expect(store.data(for: id) == Data("annoté".utf8))
        // L'écran est prévenu, sur le fil principal.
        try await Task.sleep(for: .milliseconds(200))
        #expect(await reports.results == [true])
        #expect(await reports.wasOnMainThread == [true])
    }

    @Test("Une copie de travail disparue est signalée, et l'ancien fichier reste")
    func updateFailure() async throws {
        let (store, id, session) = try makeSession()
        session.cleanUp()
        let reports = await MainActor.run { Reports() }
        let coordinator = PDFAnnotationView.Coordinator(session: session, store: store) { succeeded in
            reports.results.append(succeeded)
        }

        await callFromBackgroundThread(coordinator, item: session.url as NSURL)

        try await Task.sleep(for: .milliseconds(200))
        #expect(await reports.results == [false])
        #expect(store.data(for: id) == Data("avant".utf8))
    }

    @Test("Le Markup est demandé en mode « mise à jour du contenu »")
    func editingMode() async throws {
        let (store, _, session) = try makeSession()
        let coordinator = PDFAnnotationView.Coordinator(session: session, store: store) { _ in }
        let controller = await MainActor.run { QLPreviewController() }
        #expect(coordinator.numberOfPreviewItems(in: controller) == 1)
        #expect(coordinator.previewController(controller, editingModeFor: session.url as NSURL) == .updateContents)
    }
}
