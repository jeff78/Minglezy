import MinglezyCore
import MinglezyEditor
import SwiftUI
import UIKit

/// Ce qu'on peut faire d'une note pour la sortir de l'app (décision D119).
enum NoteExportFormat {
    case pdf
    case markdown
}

/// Un fichier d'export prêt à partager. `Identifiable` pour ouvrir la feuille de partage du système.
struct ExportedFile: Identifiable {
    let id = UUID()
    let url: URL
}

extension NoteEditorContent {
    /// Le sous-menu « Exporter » : la note en PDF ou en Markdown.
    @ViewBuilder
    var exportMenu: some View {
        Menu {
            Button {
                export(.pdf)
            } label: {
                Label {
                    Text("PDF", bundle: .module)
                } icon: {
                    Image(systemName: "doc.richtext")
                }
            }
            .accessibilityIdentifier("note.menu.export.pdf")
            Button {
                export(.markdown)
            } label: {
                Label {
                    Text("Markdown", bundle: .module)
                } icon: {
                    Image(systemName: "text.document")
                }
            }
            .accessibilityIdentifier("note.menu.export.markdown")
        } label: {
            Label {
                Text("Exporter", bundle: .module)
            } icon: {
                Image(systemName: "square.and.arrow.up")
            }
        }
        .accessibilityIdentifier("note.menu.export")
    }

    /// Construit le fichier puis ouvre la feuille de partage. La note est prise telle qu'elle est à l'écran, pas telle que la base la garde.
    func export(_ format: NoteExportFormat) {
        guard !isExporting else { return }
        isExporting = true
        let snapshot = model.exportSnapshot()
        let doneByTask = Dictionary(
            model.noteTasks.map { ($0.id, $0.status == .done) },
            uniquingKeysWith: { first, _ in first }
        )
        Task {
            defer { isExporting = false }
            // Laisse le temps d'afficher l'indicateur avant un long travail sur le fil principal.
            try? await Task.sleep(for: .milliseconds(50))
            do {
                switch format {
                case .markdown:
                    exportedFile = ExportedFile(url: try await services.export.makeNoteMarkdown(snapshot))
                case .pdf:
                    exportedFile = ExportedFile(url: try makePDF(of: snapshot, doneByTask: doneByTask))
                }
            } catch {
                showsExportError = true
            }
        }
    }

    private func makePDF(of note: Note, doneByTask: [UUID: Bool]) throws -> URL {
        let store = services.attachments
        let data = NotePDF.render(
            title: note.title,
            blocks: note.blockList,
            media: AttachmentCards.media(store: store),
            image: { block in
                guard let id = block.attachmentId, let file = store.data(for: id) else { return nil }
                return block.kind == .drawing ? DrawingRenderer.image(from: file) : UIImage(data: file)
            },
            taskIsDone: { doneByTask[$0] }
        )
        let url = try services.export.makeExportDirectory().appending(path: ExportService.exportName(of: note) + ".pdf")
        try data.write(to: url, options: .atomic)
        return url
    }
}

/// La feuille de partage du système pour un fichier : Fichiers, AirDrop, Messages, Mail, imprimer…
struct ExportSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
