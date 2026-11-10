import Foundation
import GRDB

/// L'export d'une seule note (décision D119). Même rendu Markdown que l'export complet (`NoteMarkdown`), pour une note à la fois.
extension ExportService {
    /// Vrai quand la note contient des images, des dessins ou des fichiers qu'on a sur cet iPhone : son export est alors une archive
    /// `.zip` (le texte, plus `Images/` et `Fichiers/`). Sinon c'est un seul fichier `.md`.
    public func noteNeedsArchive(_ note: Note) -> Bool {
        note.blockList.contains { block in
            block.kind.hasAttachmentFile && (block.attachmentId.map { attachments.fileExists(id: $0) } ?? false)
        }
    }

    /// Écrit la note dans un dossier temporaire et renvoie l'adresse du fichier, `.md` ou `.zip` selon `noteNeedsArchive`.
    /// La note est celle qu'on donne : l'écran la prend telle qu'elle est à l'écran, pas telle que la base la garde.
    @concurrent
    public func makeNoteMarkdown(_ note: Note, now: Date = .now) async throws -> URL {
        let blocks = note.blockList
        let taskIds = Array(Set(blocks.compactMap(\.taskId)))
        // Une case liée à une tâche prend l'état de la tâche, qui fait foi (D58).
        let doneByTask: [UUID: Bool] = try await database.reader.read { db in
            guard !taskIds.isEmpty else { return [:] }
            let tasks = try TaskItem.filter(taskIds.contains(Column("id"))).filter(Column("deletedAt") == nil).fetchAll(db)
            return Dictionary(tasks.map { ($0.id, $0.status == .done) }, uniquingKeysWith: { first, _ in first })
        }

        let (entries, filePaths) = collectFiles(of: blocks)

        let markdown = NoteMarkdown.render(
            note,
            imagePath: imagePath(prefix: ""),
            filePath: { id in filePaths[id].map(Self.encodedPath) },
            taskIsDone: { doneByTask[$0] }
        )

        let directory = try makeExportDirectory()
        let name = Self.exportName(of: note)
        guard !entries.isEmpty else {
            let url = directory.appending(path: name + ".md")
            try Data(markdown.utf8).write(to: url, options: .atomic)
            return url
        }
        let url = directory.appending(path: name + ".zip")
        let zip = try ZipWriter(url: url, modified: now)
        try zip.add(path: name + ".md", data: Data(markdown.utf8))
        for entry in entries {
            switch entry {
            case .data(let path, let data): try zip.add(path: path, data: data)
            case .file(let path, let source): try zip.add(path: path, fileAt: source)
            }
        }
        try zip.finish()
        return url
    }

    /// Un fichier à mettre dans l'archive : écrit tel quel, ou copié depuis le magasin des pièces jointes.
    private enum Entry {
        case data(path: String, Data)
        case file(path: String, URL)
    }

    /// Les images, dessins et fichiers de la note qu'on a sur cet iPhone, avec le chemin de chacun dans l'archive.
    private func collectFiles(of blocks: [NoteBlock]) -> (entries: [Entry], paths: [UUID: String]) {
        var entries: [Entry] = []
        var filePaths: [UUID: String] = [:]
        var written: Set<UUID> = []
        var takenFileNames: Set<String> = []
        for block in blocks where block.kind.hasAttachmentFile {
            // Le fichier d'une note verrouillée, qu'on exporte depuis la note ouverte, sort déchiffré (D129).
            guard let id = block.attachmentId, written.insert(id).inserted, let readable = attachments.readableURL(for: id) else {
                continue
            }
            switch block.kind {
            case .image:
                entries.append(.file(path: "\(ExportWords.imagesFolder)/\(attachments.fileName(for: id))", readable))
            case .drawing:
                // Un dessin sort en image PNG, sur papier blanc : le fichier PencilKit ne sert à personne hors de l'app.
                guard let png = attachments.data(for: id).flatMap(DrawingRenderer.pngData(from:)) else { continue }
                filePaths[id] = "\(ExportWords.imagesFolder)/\(id.uuidString).png"
                entries.append(.data(path: "\(ExportWords.imagesFolder)/\(id.uuidString).png", png))
            default:
                let fileExtension = attachments.fileExtension(for: id)
                let name = ExportPaths.unique(
                    ExportPaths.clean(Self.stem(of: block.text, fileExtension: fileExtension), fallback: ExportWords.file),
                    ext: "." + fileExtension,
                    taken: &takenFileNames
                )
                filePaths[id] = "\(ExportWords.filesFolder)/\(name)"
                entries.append(.file(path: "\(ExportWords.filesFolder)/\(name)", readable))
            }
        }
        return (entries, filePaths)
    }

    /// Le dossier temporaire d'un export d'une note en PDF, effacé avec les autres au lancement (`removeLeftoverArchives`).
    public func makeExportDirectory() throws -> URL {
        let directory = archivesDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    /// Le nom d'un fichier d'export pour cette note, sans extension.
    public static func exportName(of note: Note) -> String {
        ExportPaths.clean(note.suggestedTitle ?? "", fallback: ExportWords.untitledNote)
    }
}
