import Foundation

/// Ce que l'utilisateur a tapé dans la recherche, séparé en mots et en étiquettes (décision D91).
///
/// Un mot qui commence par un dièse et contient au moins une lettre est une étiquette : `#voyage`. Comme pour les mots,
/// l'étiquette tapée est un début : `#voy` trouve `#voyage`. Les accents et la casse sont ignorés. Un dièse seul ou suivi
/// de chiffres (`#2`) n'est pas une étiquette, il est lu comme du texte, ce qui revient à chercher le chiffre.
struct SearchQuery: Equatable {
    /// Les étiquettes demandées, sans dièse, en minuscules et sans accents.
    let tags: [String]
    /// Le reste du texte, à chercher comme des mots.
    let words: String

    init(_ text: String) {
        var tags: [String] = []
        var words: [String] = []
        for token in text.split(whereSeparator: \.isWhitespace) {
            if token.hasPrefix("#"), let tag = Self.tag(from: token) {
                if !tags.contains(tag) { tags.append(tag) }
            } else {
                words.append(String(token))
            }
        }
        self.tags = tags
        self.words = words.joined(separator: " ")
    }

    /// La note porte-t-elle toutes les étiquettes demandées ?
    func accepts(_ note: Note) -> Bool {
        let own = Self.folded(NoteTags.tags(in: note.title + "\n" + note.plainText))
        return tags.allSatisfy { wanted in own.contains { $0.hasPrefix(wanted) } }
    }

    /// Les étiquettes de la note qui répondent à la recherche, écrites avec le dièse et mises en valeur.
    func tagSnippet(for note: Note) -> String {
        NoteTags.tags(in: note.title + "\n" + note.plainText)
            .filter { own in
                let folded = Self.fold(own)
                return tags.contains { folded.hasPrefix($0) }
            }
            .map { SearchMarkup.start + NoteTags.display($0) + SearchMarkup.end }
            .joined(separator: " ")
    }

    private static func tag(from token: Substring) -> String? {
        let name = token.dropFirst().prefix { $0.isLetter || $0.isNumber || $0 == "_" }
        guard name.contains(where: \.isLetter) else { return nil }
        return fold(String(name))
    }

    private static func folded(_ tags: [String]) -> [String] {
        tags.map(fold)
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
    }
}
