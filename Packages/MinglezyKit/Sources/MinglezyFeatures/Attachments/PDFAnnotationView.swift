import MinglezyCore
import QuickLook
import SwiftUI

/// Ce qu'ouvre l'annotation d'un PDF : la pièce jointe, et une copie de travail dans un dossier temporaire.
struct PDFAnnotationSession: Identifiable {
    let id = UUID()
    let attachmentId: UUID
    /// La copie que le Markup du système modifie. Le fichier de la note n'est touché qu'à l'enregistrement.
    let url: URL

    /// Prépare la copie de travail, sous le nom du document pour que le système l'affiche en titre. `nil` si la copie échoue.
    static func make(attachmentId: UUID, name: String, store: AttachmentStore) -> PDFAnnotationSession? {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "Annotations", directoryHint: .isDirectory)
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let url = directory.appending(path: fileName(from: name))
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Le PDF d'une note verrouillée est copié déchiffré. À l'enregistrement, le magasin le chiffre de nouveau (D129).
            guard let readable = store.readableURL(for: attachmentId) else { throw CocoaError(.fileReadNoPermission) }
            try FileManager.default.copyItem(at: readable, to: url)
        } catch {
            try? FileManager.default.removeItem(at: directory)
            return nil
        }
        return PDFAnnotationSession(attachmentId: attachmentId, url: url)
    }

    /// Un nom de fichier sûr, qui finit par « .pdf ».
    static func fileName(from name: String) -> String {
        let stem = (name as NSString).pathExtension.lowercased() == "pdf" ? (name as NSString).deletingPathExtension : name
        let cleaned = String(stem.map { "/\\:".contains($0) || $0.unicodeScalars.contains { $0.value < 32 } ? "-" : $0 })
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return (cleaned.isEmpty ? String(localized: "Document", bundle: .module) : String(cleaned.prefix(80))) + ".pdf"
    }

    /// Efface la copie de travail et son dossier.
    func cleanUp() {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }
}

/// Annoter un PDF avec le Markup du système : stylo, feutre, couleurs, formes, règle, texte, signature (décision D87).
/// L'aperçu de QuickLook en mode « mise à jour du contenu » écrit les annotations dans le fichier de travail.
struct PDFAnnotationView: UIViewControllerRepresentable {
    let session: PDFAnnotationSession
    /// Le magasin dont le fichier est remplacé par le PDF annoté.
    let store: AttachmentStore
    /// Appelé sur le fil principal après chaque enregistrement du système : `true` si le fichier de la note a été remplacé.
    let onUpdate: @MainActor (Bool) -> Void
    /// Appelé quand on touche « Terminé ».
    let onDone: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(session: session, store: store, onUpdate: onUpdate)
    }

    /// QuickLook n'affiche sa barre d'outils, avec le bouton du Markup, que dans une pile de navigation.
    func makeUIViewController(context: Context) -> UINavigationController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        controller.delegate = context.coordinator
        // Le bouton « Terminé » du système, dessiné comme dans les apps d'Apple (D133).
        controller.navigationItem.leftBarButtonItem = UIBarButtonItem(systemItem: .done, primaryAction: UIAction { _ in onDone() })
        controller.navigationItem.leftBarButtonItem?.accessibilityIdentifier = "pdf.done"
        return UINavigationController(rootViewController: controller)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    /// Le système appelle ces méthodes depuis le fil de son choix, pas toujours le principal : le coordinateur n'est donc lié à
    /// aucun fil. Une version liée au fil principal plantait (`EXC_BREAKPOINT`) à l'enregistrement des annotations.
    /// Il remplace lui-même le fichier, puis prévient l'écran sur le fil principal.
    nonisolated final class Coordinator: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate, @unchecked Sendable {
        let session: PDFAnnotationSession
        let store: AttachmentStore
        let onUpdate: @MainActor (Bool) -> Void

        init(session: PDFAnnotationSession, store: AttachmentStore, onUpdate: @escaping @MainActor (Bool) -> Void) {
            self.session = session
            self.store = store
            self.onUpdate = onUpdate
        }

        nonisolated func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        nonisolated func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem {
            session.url as NSURL
        }

        nonisolated func previewController(
            _ controller: QLPreviewController,
            editingModeFor previewItem: any QLPreviewItem
        ) -> QLPreviewItemEditingMode {
            .updateContents
        }

        nonisolated func previewController(_ controller: QLPreviewController, didUpdateContentsOf previewItem: any QLPreviewItem) {
            // Le fichier est remplacé ici, tout de suite : la copie de travail est effacée à la fermeture de l'aperçu.
            let succeeded: Bool
            do {
                try store.replaceContents(of: session.attachmentId, withFileAt: session.url)
                succeeded = true
            } catch {
                succeeded = false
            }
            let callback = onUpdate
            Task { @MainActor in callback(succeeded) }
        }
    }
}
