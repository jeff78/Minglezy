import Foundation
import GRDB

/// Ce que contient une archive d'export.
public struct ExportSummary: Sendable, Equatable {
    public var notes: Int
    public var tasks: Int
    public var images: Int
    /// Les vidéos, sons et fichiers joints aux notes.
    public var files = 0
}

/// Noms de fichiers et de dossiers de l'archive : sans caractère interdit, sans doublon.
enum ExportPaths {
    private static let forbidden: Set<Character> = ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]

    /// Un nom de fichier ne peut pas dépasser 255 octets sur macOS, Linux ou Windows. On en garde 200 au plus,
    /// ce qui laisse la place à « 2 » et « .md ». Sans cette limite, 80 caractères en hindi, en emoji ou avec des
    /// accents empilés donnent un nom que personne ne peut extraire de l'archive.
    static let maximumBytes = 200

    /// Un nom utilisable sur tous les systèmes. Les caractères interdits deviennent « - », les points
    /// en tête sont retirés (fichier caché) et le nom est coupé à 80 caractères et 200 octets.
    static func clean(_ raw: String, fallback: String) -> String {
        let normalized = raw.precomposedStringWithCanonicalMapping
        let replaced = String(
            normalized.map { character in
                forbidden.contains(character) || character.unicodeScalars.contains { $0.value < 32 } ? "-" : character
            }
        )
        var name = replaced.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        name = String(name.prefix(80))
        // Coupé entre deux caractères, jamais au milieu d'un caractère.
        while name.utf8.count > maximumBytes { name.removeLast() }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? fallback : name
    }

    /// Ajoute « 2 », « 3 »… tant que le nom est déjà pris dans le dossier. La casse ne compte pas :
    /// macOS et Windows ne distinguent pas « Idée » de « idée ».
    static func unique(_ base: String, ext: String = "", taken: inout Set<String>) -> String {
        var candidate = base + ext
        var counter = 2
        while taken.contains(candidate.lowercased()) {
            candidate = "\(base) \(counter)\(ext)"
            counter += 1
        }
        taken.insert(candidate.lowercased())
        return candidate
    }
}

/// Exporte toutes les données en une archive ZIP : notes en Markdown rangées comme les dossiers,
/// images, tâches en Markdown et en CSV. Rien n'est envoyé nulle part, tout est construit sur l'appareil.
///
/// ```
/// Notes/            une sous-arborescence par dossier, un fichier .md par note
/// Images/           les images des notes et leurs dessins (en PNG)
/// Fichiers/         les vidéos, sons et fichiers joints aux notes
/// Taches.md
/// Taches.csv
/// ```
public final class ExportService: Sendable {
    let database: AppDatabase
    let attachments: AttachmentStore
    /// Le dossier temporaire qui reçoit les archives, une par export.
    let archivesDirectory: URL

    public init(
        database: AppDatabase,
        attachments: AttachmentStore,
        archivesDirectory: URL = FileManager.default.temporaryDirectory.appending(path: "Exports", directoryHint: .isDirectory)
    ) {
        self.database = database
        self.attachments = attachments
        self.archivesDirectory = archivesDirectory
    }

    /// Efface les archives des exports précédents. La feuille de partage en garde une copie, mais l'original restait
    /// dans le dossier temporaire : une copie complète des notes et des images à chaque export, y compris de ce qui a
    /// été supprimé depuis. À appeler au lancement, quand aucun partage n'est en cours.
    @concurrent
    public func removeLeftoverArchives() async {
        try? FileManager.default.removeItem(at: archivesDirectory)
    }

    /// Construit l'archive dans un dossier temporaire et renvoie son adresse. Les éléments à la corbeille n'y figurent pas.
    @concurrent
    public func makeArchive(now: Date = .now, locale: Locale = .current) async throws -> (url: URL, summary: ExportSummary) {
        let (notes, tasks, spaces) = try await database.reader.read { db in
            (
                try Note.filter(Column("deletedAt") == nil).order(Column("createdAt")).fetchAll(db).filter(\.isExportable),
                try TaskItem.filter(Column("deletedAt") == nil).order(Column("createdAt")).fetchAll(db),
                try Space.fetchAll(db)
            )
        }

        let directory = archivesDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "Minglezy-\(ExportDates.day(now)).zip")
        let zip = try ZipWriter(url: url, modified: now)

        let layout = Layout(spaces: spaces)
        // Une case liée à une tâche prend l'état de la tâche, qui fait foi (D58).
        let doneByTask = Dictionary(tasks.map { ($0.id, $0.status == .done) }, uniquingKeysWith: { first, _ in first })
        var summary = ExportSummary(notes: 0, tasks: tasks.count, images: 0)
        var folders: [String: Set<String>] = [:]
        var writtenImages: Set<UUID> = []
        // Les fichiers joints gardent leur nom, rendu unique sans tenir compte de la casse.
        var filePaths: [UUID: String] = [:]
        var takenFileNames: Set<String> = []
        // Les dessins déjà rendus en PNG de la note en cours, écrits dans l'archive juste après son texte.
        var drawingImages: [UUID: Data] = [:]

        for note in notes {
            let folder = layout.folderPath(for: note.spaceId)
            let name = ExportPaths.unique(
                ExportPaths.clean(note.suggestedTitle ?? "", fallback: ExportWords.untitledNote),
                ext: ".md",
                taken: &folders[folder, default: []]
            )
            // Depuis « Notes/Maison/Idée.md », les images sont à « ../../Images ».
            let depth = folder.split(separator: "/").count
            let prefix = String(repeating: "../", count: depth)

            let blocks = note.blockList
            for block in blocks where block.kind.hasAttachmentFile && block.kind != .image {
                guard let id = block.attachmentId, filePaths[id] == nil, attachments.fileExists(id: id) else { continue }
                if block.kind == .drawing {
                    // Un dessin sort en image PNG, sur papier blanc : le fichier PencilKit ne sert à personne hors de l'app.
                    guard let png = attachments.data(for: id).flatMap(DrawingRenderer.pngData(from:)) else { continue }
                    filePaths[id] = "\(ExportWords.imagesFolder)/\(id.uuidString).png"
                    drawingImages[id] = png
                    continue
                }
                let fileExtension = attachments.fileExtension(for: id)
                let name = ExportPaths.unique(
                    ExportPaths.clean(Self.stem(of: block.text, fileExtension: fileExtension), fallback: ExportWords.file),
                    ext: "." + fileExtension,
                    taken: &takenFileNames
                )
                filePaths[id] = "\(ExportWords.filesFolder)/\(name)"
            }

            let markdown = NoteMarkdown.render(
                note,
                imagePath: imagePath(prefix: prefix),
                filePath: { id in filePaths[id].map { prefix + Self.encodedPath($0) } },
                taskIsDone: { doneByTask[$0] }
            )
            try zip.add(path: "\(folder)/\(name)", data: Data(markdown.utf8))
            summary.notes += 1

            for block in blocks where block.kind.hasAttachmentFile {
                guard let id = block.attachmentId, writtenImages.insert(id).inserted, attachments.fileExists(id: id) else { continue }
                if block.kind == .image {
                    try zip.add(path: "\(ExportWords.imagesFolder)/\(attachments.fileName(for: id))", fileAt: attachments.fileURL(for: id))
                    summary.images += 1
                } else if block.kind == .drawing {
                    guard let png = drawingImages.removeValue(forKey: id), let path = filePaths[id] else { continue }
                    try zip.add(path: path, data: png)
                    summary.images += 1
                } else if let path = filePaths[id] {
                    try zip.add(path: path, fileAt: attachments.fileURL(for: id))
                    summary.files += 1
                }
            }
        }

        let spaceNames = Dictionary(spaces.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let noteTitles = Dictionary(notes.map { ($0.id, $0.suggestedTitle ?? "") }, uniquingKeysWith: { first, _ in first })
        let markdown = TaskExport.markdown(tasks) { spaceNames[$0] }
        let csv = TaskExport.csv(tasks, locale: locale) {
            spaceNames[$0]
        } noteTitle: {
            noteTitles[$0]
        }
        try zip.add(path: "Taches.md", data: Data(markdown.utf8))
        try zip.add(path: "Taches.csv", data: Data(csv.utf8))
        try zip.finish()
        return (url, summary)
    }

    /// Le nom affiché d'un fichier sans son extension, pour ne pas l'écrire deux fois (« contrat.pdf » devient « contrat »).
    static func stem(of name: String, fileExtension: String) -> String {
        let nsName = name as NSString
        return nsName.pathExtension.lowercased() == fileExtension.lowercased() ? nsName.deletingPathExtension : name
    }

    /// Un chemin de l'archive dans un lien Markdown : chaque composante est encodée, les `/` restent.
    static func encodedPath(_ path: String) -> String {
        path.split(separator: "/", omittingEmptySubsequences: false)
            .map { String($0).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? String($0) }
            .joined(separator: "/")
    }

    /// Le chemin d'une image depuis le fichier d'une note, `nil` si son fichier manque.
    func imagePath(prefix: String) -> (UUID) -> String? {
        { id in
            guard self.attachments.fileExists(id: id) else { return nil }
            return "\(prefix)\(ExportWords.imagesFolder)/\(self.attachments.fileName(for: id))"
        }
    }

    /// Les dossiers de l'archive pour chaque espace, sur deux niveaux comme dans l'app (décision D19).
    private struct Layout {
        private var paths: [UUID: String] = [:]

        init(spaces: [Space]) {
            let tree = SpaceTree(spaces: spaces)
            var takenAtRoot: Set<String> = []
            for root in tree.roots {
                let rootName = ExportPaths.unique(ExportPaths.clean(root.name, fallback: ExportWords.unnamedFolder), taken: &takenAtRoot)
                paths[root.id] = "\(ExportWords.notesFolder)/\(rootName)"
                var taken: Set<String> = []
                for child in tree.children(of: root.id) {
                    let childName = ExportPaths.unique(ExportPaths.clean(child.name, fallback: ExportWords.unnamedFolder), taken: &taken)
                    paths[child.id] = "\(ExportWords.notesFolder)/\(rootName)/\(childName)"
                }
            }
        }

        /// Le dossier d'une note. Sans espace, ou dans un espace disparu ou à la corbeille : à la racine des notes.
        func folderPath(for spaceId: UUID?) -> String {
            spaceId.flatMap { paths[$0] } ?? ExportWords.notesFolder
        }
    }
}

extension Note {
    /// Une note vide n'est pas exportée. Une note verrouillée non plus : son contenu est chiffré et sa clé n'est pas à l'export (D94).
    fileprivate var isExportable: Bool {
        !isBlank && !isLocked
    }
}
