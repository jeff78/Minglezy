import Foundation

/// Rend une note en Markdown : titre, puis ses blocs. Lisible tel quel et par Obsidian, Bear, iA Writer et les autres.
public enum NoteMarkdown {
    /// - Parameters:
    ///   - imagePath: le chemin, relatif au fichier de la note, de l'image d'une pièce jointe, ou `nil` si elle manque.
    ///   - taskIsDone: l'état d'une tâche liée à une case, ou `nil` si elle n'existe pas. La tâche fait foi (D58) :
    ///     sans elle, la case garde l'état enregistré dans la note.
    public static func render(
        _ note: Note,
        imagePath: (UUID) -> String?,
        taskIsDone: (UUID) -> Bool? = { _ in nil }
    ) -> String {
        var sections: [String] = []

        var meta = ["created: \(ExportDates.moment(note.createdAt))", "updated: \(ExportDates.moment(note.updatedAt))"]
        if note.isFavorite { meta.append("favorite: true") }
        sections.append("---\n" + meta.joined(separator: "\n") + "\n---")

        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty {
            sections.append("# " + title)
        }

        // Les éléments de liste qui se suivent restent collés, le reste est séparé par une ligne vide.
        var currentList: [String] = []
        func flushList() {
            if !currentList.isEmpty {
                sections.append(currentList.joined(separator: "\n"))
                currentList = []
            }
        }
        for block in note.blockList {
            switch block.kind {
            case .bullet:
                currentList.append("- " + block.text)
            case .checkbox:
                let isChecked = block.taskId.flatMap(taskIsDone) ?? block.isChecked
                currentList.append((isChecked ? "- [x] " : "- [ ] ") + block.text)
            case .heading:
                flushList()
                sections.append("## " + block.text)
            case .image:
                flushList()
                if let id = block.attachmentId, let path = imagePath(id) {
                    sections.append("![](\(path))")
                }
            case .paragraph:
                flushList()
                if !block.text.isEmpty {
                    sections.append(escapeLineStart(block.text))
                }
            }
        }
        flushList()
        return sections.joined(separator: "\n\n") + "\n"
    }

    /// Un paragraphe qui commence comme du Markdown (« - », « # », « 1. ») garderait sa forme de texte.
    static func escapeLineStart(_ text: String) -> String {
        guard let first = text.first else { return text }
        if "#>-*+".contains(first) { return "\\" + text }
        let digits = text.prefix { $0.isNumber }
        if !digits.isEmpty, text.dropFirst(digits.count).first == "." { return "\\" + text }
        return text
    }
}
