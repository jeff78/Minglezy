import Foundation
import GRDB

/// Découpeur de l'index de recherche (D147).
///
/// Il part de `unicode61` sans les accents, qui sépare les mots aux espaces et à la ponctuation. Deux choses changent :
/// - les signes combinants (catégorie M) restent dans le mot, sans quoi l'hindi serait coupé à chaque voyelle ;
/// - le japonais et le chinois s'écrivent sans espaces, donc `unicode61` rend une proposition entière comme un seul mot.
///   Ces morceaux sont redécoupés caractère par caractère, à l'index comme à la recherche, pour qu'un mot au milieu
///   d'une phrase soit trouvé.
final class SearchTokenizer: FTS5WrapperTokenizer {
    static let name = "minglezy"
    let wrappedTokenizer: any FTS5Tokenizer

    init(db: Database, arguments: [String]) throws {
        wrappedTokenizer = try db.makeTokenizer(.unicode61(diacritics: .remove, categories: "L* N* Co M*"))
    }

    func accept(
        token: String,
        flags: FTS5TokenFlags,
        for tokenization: FTS5Tokenization,
        tokenCallback: FTS5WrapperTokenCallback
    ) throws {
        guard Self.isWrittenWithoutSpaces(token) else {
            try tokenCallback(token, flags)
            return
        }
        for word in Self.words(of: token) {
            try tokenCallback(word, flags)
        }
    }

    /// Vrai si le texte contient des idéogrammes, des hiragana ou des katakana.
    static func isWrittenWithoutSpaces(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF, 0x31F0...0x31FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0xFF66...0xFF9F,
                0x20000...0x3134F:
                true
            default:
                false
            }
        }
    }

    /// Les morceaux d'un texte japonais ou chinois : chaque idéogramme ou kana est un mot, le reste (lettres latines, chiffres)
    /// reste groupé. La recherche découpe la saisie de la même façon et cherche ces caractères à la suite : un mot est trouvé
    /// partout dans la phrase, sans dépendre d'un dictionnaire qui couperait autrement selon la langue supposée.
    static func words(of text: String) -> [String] {
        var words: [String] = []
        var pending = ""
        for character in text {
            if isWrittenWithoutSpaces(String(character)) {
                if !pending.isEmpty { words.append(pending); pending = "" }
                words.append(String(character))
            } else {
                pending.append(character)
            }
        }
        if !pending.isEmpty { words.append(pending) }
        return words
    }
}
