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

        // Les éléments de liste, les citations et les blocs de texte qui se suivent restent groupés,
        // le reste est séparé par une ligne vide.
        var currentList: [String] = []
        var currentQuote: [String] = []
        var currentCode: [String] = []
        var numberedCount = 0
        func flushList() {
            if !currentList.isEmpty {
                sections.append(currentList.joined(separator: "\n"))
                currentList = []
            }
        }
        func flushQuote() {
            if !currentQuote.isEmpty {
                sections.append(currentQuote.joined(separator: "\n>\n"))
                currentQuote = []
            }
        }
        func flushCode() {
            if !currentCode.isEmpty {
                sections.append("```\n" + currentCode.joined(separator: "\n") + "\n```")
                currentCode = []
            }
        }
        func flushQuotesAndCode() {
            flushQuote()
            flushCode()
        }
        func flushGroups() {
            flushList()
            flushQuotesAndCode()
        }
        for block in note.blockList {
            if block.kind != .numbered { numberedCount = 0 }
            switch block.kind {
            case .bullet, .numbered, .checkbox:
                flushQuotesAndCode()
                switch block.kind {
                case .bullet:
                    currentList.append("- " + styled(block))
                case .numbered:
                    numberedCount += 1
                    currentList.append("\(numberedCount). " + styled(block))
                default:
                    let isChecked = block.taskId.flatMap(taskIsDone) ?? block.isChecked
                    currentList.append((isChecked ? "- [x] " : "- [ ] ") + styled(block))
                }
            case .quote:
                flushList()
                flushCode()
                currentQuote.append("> " + styled(block))
            case .monospaced:
                flushList()
                flushQuote()
                currentCode.append(block.text)
            case .heading:
                flushGroups()
                sections.append("## " + styled(block))
            case .subheading:
                flushGroups()
                sections.append("### " + styled(block))
            case .image:
                flushGroups()
                if let id = block.attachmentId, let path = imagePath(id) {
                    sections.append("![](\(path))")
                }
            case .table:
                flushGroups()
                if let table = tableMarkdown(block.cells) { sections.append(table) }
            case .paragraph:
                flushGroups()
                if !block.text.isEmpty {
                    sections.append((needsLineStartEscape(block.text) ? "\\" : "") + styled(block))
                }
            }
        }
        flushGroups()
        return sections.joined(separator: "\n\n") + "\n"
    }

    /// Le texte du bloc avec ses mises en forme : `**gras**`, `*italique*`, `<u>souligné</u>`.
    /// Les espaces au bord d'une plage restent dehors, sinon le Markdown ne reconnaîtrait pas la mise en forme.
    static func styled(_ block: NoteBlock) -> String {
        let text = block.text as NSString
        let spans = NoteBlock.cleaned(block.spans, textLength: text.length)
        guard !spans.isEmpty else { return block.text }
        var result = ""
        var cursor = 0
        for span in spans {
            result += text.substring(with: NSRange(location: cursor, length: span.location - cursor))
            let piece = text.substring(with: NSRange(location: span.location, length: span.length))
            let core = piece.trimmingCharacters(in: .whitespaces)
            if core.isEmpty {
                result += piece
            } else {
                let leading = String(piece.prefix { $0 == " " || $0 == "\t" })
                let trailing = String(piece.reversed().prefix { $0 == " " || $0 == "\t" })
                var marked = core
                if span.style.contains(.underline) { marked = "<u>" + marked + "</u>" }
                if span.style.contains(.bold) && span.style.contains(.italic) {
                    marked = "***" + marked + "***"
                } else if span.style.contains(.bold) {
                    marked = "**" + marked + "**"
                } else if span.style.contains(.italic) {
                    marked = "*" + marked + "*"
                }
                result += leading + marked + trailing
            }
            cursor = span.location + span.length
        }
        result += text.substring(from: cursor)
        return result
    }

    /// Un tableau Markdown : la première ligne sert d'en-tête. `nil` pour un tableau sans cellule.
    static func tableMarkdown(_ cells: [[String]]) -> String? {
        let columns = cells.map(\.count).max() ?? 0
        guard columns > 0, !cells.isEmpty else { return nil }
        func line(_ row: [String]) -> String {
            let padded = row + Array(repeating: "", count: columns - row.count)
            let escaped = padded.map {
                $0.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
            }
            return "| " + escaped.joined(separator: " | ") + " |"
        }
        var lines = [line(cells[0]), "| " + Array(repeating: "---", count: columns).joined(separator: " | ") + " |"]
        lines += cells.dropFirst().map(line)
        return lines.joined(separator: "\n")
    }

    /// Un paragraphe qui commence comme du Markdown (« - », « # », « 1. ») garderait sa forme de texte.
    static func escapeLineStart(_ text: String) -> String {
        needsLineStartEscape(text) ? "\\" + text : text
    }

    static func needsLineStartEscape(_ text: String) -> Bool {
        guard let first = text.first else { return false }
        if "#>-*+".contains(first) { return true }
        let digits = text.prefix { $0.isNumber }
        return !digits.isEmpty && text.dropFirst(digits.count).first == "."
    }
}
