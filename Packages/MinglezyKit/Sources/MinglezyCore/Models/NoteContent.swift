import Foundation

/// Conversion entre la liste de blocs et ses formes stockées.
public enum NoteContent {
    public static func encode(_ blocks: [NoteBlock]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(blocks), let json = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return json
    }

    public static func decode(_ json: String) -> [NoteBlock] {
        guard let data = json.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([NoteBlock].self, from: data)) ?? []
    }

    /// Retire les blocs vides de la fin. Une note sans aucun contenu devient une liste vide.
    public static func normalized(_ blocks: [NoteBlock]) -> [NoteBlock] {
        var result = blocks
        while let last = result.last, last.isBlank {
            result.removeLast()
        }
        return result
    }

    /// Texte brut utilisé par la recherche et l'export. Les images sont ignorées, et chaque ligne d'un tableau
    /// devient une ligne de texte dont les cellules sont séparées par une espace. Le nom d'un fichier, d'une vidéo ou d'un
    /// son, le titre et l'adresse d'un lien et le nom d'un lieu y sont, pour qu'on les retrouve en cherchant.
    public static func plainText(of blocks: [NoteBlock]) -> String {
        blocks.filter { $0.kind != .image }.map { plainLine(of: $0) }.joined(separator: "\n")
    }

    private static func plainLine(of block: NoteBlock) -> String {
        if block.kind == .link { return [block.text, block.url ?? ""].filter { !$0.isEmpty }.joined(separator: " ") }
        guard block.kind == .table else { return block.text }
        return block.cells
            .map { $0.map { $0.replacingOccurrences(of: "\n", with: " ") }.filter { !$0.isEmpty }.joined(separator: " ") }
            .joined(separator: "\n")
    }
}

extension Note {
    /// Les blocs de la note, décodés depuis le JSON stocké.
    public var blockList: [NoteBlock] {
        NoteContent.decode(blocks)
    }

    /// Remplace le contenu et recalcule le texte brut.
    public mutating func setBlocks(_ list: [NoteBlock]) {
        let normalized = NoteContent.normalized(list)
        blocks = NoteContent.encode(normalized)
        plainText = NoteContent.plainText(of: normalized)
    }

    /// Vrai tant que l'utilisateur n'a rien écrit, ni titre ni contenu.
    public var isBlank: Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && blocks == "[]"
    }

    /// Le titre de la note, ou sa première ligne de texte à défaut. `nil` si elle est vide.
    public var suggestedTitle: String? {
        NoteContent.suggestedTitle(title: title, plainText: plainText)
    }
}

extension NoteContent {
    /// Le titre, ou la première ligne du texte à défaut. `plainText` peut n'être que le début du texte.
    public static func suggestedTitle(title: String, plainText: String) -> String? {
        let own = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !own.isEmpty { return own }
        return
            plainText
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }
}
