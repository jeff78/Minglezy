import Foundation

/// Les étiquettes d'une note : les mots précédés d'un dièse dans son texte, comme #idée ou #voyage_2027 (décision D80).
///
/// Elles ne sont pas enregistrées à part. Elles se lisent dans le texte à chaque fois, donc elles ne peuvent jamais
/// être en retard sur le contenu, ni ailleurs que dans la note après une synchronisation.
public enum NoteTags {
    /// Les étiquettes du texte, en minuscules, sans doublon, dans l'ordre où elles apparaissent.
    /// Un dièse compte au début du texte ou après une espace, un retour à la ligne ou une parenthèse ouvrante.
    /// Il faut au moins une lettre : `#1` ou `#2027` ne sont pas des étiquettes. Un titre Markdown (`# Titre`) non plus.
    public static func tags(in text: String) -> [String] {
        guard text.contains("#") else { return [] }
        var result: [String] = []
        var seen = Set<String>()
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            defer { index += 1 }
            guard characters[index] == "#", index == 0 || canPrecede(characters[index - 1]) else { continue }
            var end = index + 1
            while end < characters.count, isTagCharacter(characters[end]) { end += 1 }
            guard end > index + 1 else { continue }
            let name = String(characters[(index + 1) ..< end])
            guard name.contains(where: \.isLetter) else { continue }
            let tag = name.lowercased()
            if seen.insert(tag).inserted { result.append(tag) }
            index = end - 1
        }
        return result
    }

    private static func canPrecede(_ character: Character) -> Bool {
        character.isWhitespace || character == "(" || character == "["
    }

    private static func isTagCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    /// L'étiquette telle qu'on l'écrit dans une note.
    public static func display(_ tag: String) -> String {
        "#" + tag
    }
}
