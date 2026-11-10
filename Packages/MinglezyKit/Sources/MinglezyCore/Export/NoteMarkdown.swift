import Foundation

/// Rend une note en Markdown : titre, puis ses blocs. Lisible tel quel et par Obsidian, Bear, iA Writer et les autres.
public enum NoteMarkdown {
    /// - Parameters:
    ///   - imagePath: le chemin, relatif au fichier de la note, de l'image d'une pièce jointe, ou `nil` si elle manque.
    ///   - filePath: le chemin, relatif au fichier de la note, d'une vidéo, d'un son ou d'un fichier, ou `nil` s'il manque.
    ///   - taskIsDone: l'état d'une tâche liée à une case, ou `nil` si elle n'existe pas. La tâche fait foi (D58) :
    ///     sans elle, la case garde l'état enregistré dans la note.
    public static func render(
        _ note: Note,
        imagePath: (UUID) -> String?,
        filePath: (UUID) -> String? = { _ in nil },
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
            case .title:
                flushGroups()
                sections.append("# " + styled(block))
            case .heading:
                flushGroups()
                sections.append("## " + styled(block))
            case .subheading:
                flushGroups()
                sections.append("### " + styled(block))
            case .image, .video, .audio, .file, .link, .place, .drawing, .graph:
                flushGroups()
                if let line = attachmentMarkdown(block, imagePath: imagePath, filePath: filePath) { sections.append(line) }
            case .table:
                flushGroups()
                if let table = tableMarkdown(block) { sections.append(table) }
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

    /// Une image, une vidéo, un son, un fichier, un lien ou un lieu. Un fichier absent est omis sans casser la note.
    static func attachmentMarkdown(_ block: NoteBlock, imagePath: (UUID) -> String?, filePath: (UUID) -> String?) -> String? {
        switch block.kind {
        case .image:
            return block.attachmentId.flatMap(imagePath).map { "![](\($0))" }
        case .drawing:
            return block.attachmentId.flatMap(filePath).map { "![](\($0))" }
        case .video, .audio, .file:
            guard let path = block.attachmentId.flatMap(filePath) else { return nil }
            return "[\(linkText(block.text.isEmpty ? path : block.text))](\(destination(path)))"
        case .link:
            guard let url = block.url, !url.isEmpty else { return nil }
            return "[\(linkText(block.text.isEmpty ? url : block.text))](\(destination(url)))"
        case .place:
            guard let latitude = block.latitude, let longitude = block.longitude else { return nil }
            let name = block.text.isEmpty ? ExportWords.place : block.text
            return "[\(linkText(name))](\(destination(mapsURL(block.text, latitude, longitude))))"
        case .graph:
            // Un graphique n'a pas de fichier : sa fonction s'écrit en code, pour qu'on puisse la retracer ailleurs.
            let function = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !function.isEmpty else { return nil }
            let code = "`" + function.replacingOccurrences(of: "`", with: "'") + "`"
            return String(localized: "Graphique de \(code)", bundle: .minglezyCore)
        default:
            return nil
        }
    }

    /// Le texte d'un lien Markdown : les crochets sont protégés.
    static func linkText(_ text: String) -> String {
        text.replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
    }

    /// L'adresse d'un lien Markdown, sans espace ni parenthèse qui le couperaient. Les chemins de l'archive sont encodés
    /// composante par composante, pour garder les `/` et les `..`.
    static func destination(_ address: String) -> String {
        var result = ""
        for character in address {
            switch character {
            case " ": result += "%20"
            case "(": result += "%28"
            case ")": result += "%29"
            case "<": result += "%3C"
            case ">": result += "%3E"
            default: result.append(character)
            }
        }
        return result
    }

    /// Un lieu sur Plans d'Apple, lisible par un navigateur sur n'importe quel appareil.
    static func mapsURL(_ name: String, _ latitude: Double, _ longitude: Double) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+#")
        let query = name.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
        let position = String(format: "%.6f,%.6f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
        return "https://maps.apple.com/?ll=\(position)" + (query.isEmpty ? "" : "&q=\(query)")
    }

    /// Le texte du bloc avec ses mises en forme : `**gras**`, `*italique*`, `~~barré~~`, `<u>souligné</u>`.
    /// Les couleurs et l'alignement n'ont pas d'équivalent en Markdown, ils sont laissés de côté.
    static func styled(_ block: NoteBlock) -> String {
        styled(block.text, spans: block.spans)
    }

    /// Les espaces au bord d'une plage restent dehors, sinon le Markdown ne reconnaîtrait pas la mise en forme.
    static func styled(_ string: String, spans: [NoteBlock.Span]) -> String {
        let text = string as NSString
        let spans = NoteBlock.cleaned(spans, textLength: text.length).filter { !$0.style.isEmpty || $0.noteLink != nil }
        guard !spans.isEmpty else { return string }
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
                if span.style.contains(.strikethrough) { marked = "~~" + marked + "~~" }
                if span.style.contains(.bold) && span.style.contains(.italic) {
                    marked = "***" + marked + "***"
                } else if span.style.contains(.bold) {
                    marked = "**" + marked + "**"
                } else if span.style.contains(.italic) {
                    marked = "*" + marked + "*"
                }
                // Un lien vers une autre note : une adresse `minglezy://note/…` que l'app rouvre.
                if let target = span.noteLink.flatMap(UUID.init(uuidString:)) {
                    marked = "[" + marked + "](" + NoteLink.url(for: target).absoluteString + ")"
                }
                result += leading + marked + trailing
            }
            cursor = span.location + span.length
        }
        result += text.substring(from: cursor)
        return result
    }

    /// Un tableau Markdown : la première ligne sert d'en-tête. `nil` pour un tableau sans cellule.
    /// Une cellule sur plusieurs lignes les sépare par `<br>`, la seule façon d'en écrire une dans un tableau Markdown.
    static func tableMarkdown(_ block: NoteBlock) -> String? {
        let cells = block.cells
        let columns = cells.map(\.count).max() ?? 0
        guard columns > 0, !cells.isEmpty else { return nil }
        func line(_ row: [String], rowIndex: Int) -> String {
            let padded = row + Array(repeating: "", count: columns - row.count)
            let escaped = padded.enumerated().map { column, text in
                styled(text, spans: block.spans(row: rowIndex, column: column))
                    .replacingOccurrences(of: "|", with: "\\|")
                    .replacingOccurrences(of: "\r\n", with: "<br>")
                    .replacingOccurrences(of: "\n", with: "<br>")
            }
            return "| " + escaped.joined(separator: " | ") + " |"
        }
        var lines = [line(cells[0], rowIndex: 0), "| " + Array(repeating: "---", count: columns).joined(separator: " | ") + " |"]
        lines += cells.enumerated().dropFirst().map { line($0.element, rowIndex: $0.offset) }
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
