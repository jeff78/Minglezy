import CryptoKit
import Foundation

/// Le chiffrement du contenu d'une note verrouillée (décisions D94 à D96).
///
/// Une note verrouillée garde son titre en clair. Son contenu, le JSON des blocs, est remplacé dans `blocks` par une
/// enveloppe `locked:1:` suivie du texte chiffré en base 64 (AES-GCM). Le reste de l'app n'a rien à savoir : l'enveloppe
/// n'est pas du JSON, donc elle se lit comme une note sans bloc, et elle voyage vers iCloud comme n'importe quel texte.
public enum NoteCipher {
    public static let prefix = "locked:1:"
    /// Données associées au chiffrement. Elles ne dépendent pas de la note : une copie en conflit ou un doublon garde son
    /// enveloppe telle quelle sous un autre identifiant et doit rester lisible.
    private static let context = Data("minglezy.note.v1".utf8)

    public enum Failure: Error, Equatable {
        case notSealed
        case unreadable
    }

    public static func isSealed(_ blocks: String) -> Bool {
        blocks.hasPrefix(prefix)
    }

    public static func seal(_ blocks: String, with key: SymmetricKey) throws -> String {
        let box = try AES.GCM.seal(Data(blocks.utf8), using: key, authenticating: context)
        guard let combined = box.combined else { throw Failure.unreadable }
        return prefix + combined.base64EncodedString()
    }

    /// Le JSON des blocs. Une mauvaise clé, ou une enveloppe abîmée, lève `unreadable`.
    public static func open(_ envelope: String, with key: SymmetricKey) throws -> String {
        guard isSealed(envelope) else { throw Failure.notSealed }
        guard let combined = Data(base64Encoded: String(envelope.dropFirst(prefix.count))),
            let box = try? AES.GCM.SealedBox(combined: combined),
            let clear = try? AES.GCM.open(box, using: key, authenticating: context),
            let text = String(data: clear, encoding: .utf8)
        else { throw Failure.unreadable }
        return text
    }
}

extension Note {
    /// Vrai quand le contenu de la note est chiffré.
    public var isLocked: Bool {
        NoteCipher.isSealed(blocks)
    }

    /// La note avec son contenu chiffré. Son texte brut est vidé : il ne doit rester nulle part en clair, ni dans l'index de
    /// recherche, ni dans les aperçus. Une note déjà verrouillée est rendue telle quelle.
    public func sealed(with key: SymmetricKey) throws -> Note {
        guard !isLocked else { return self }
        var copy = self
        copy.blocks = try NoteCipher.seal(blocks, with: key)
        copy.plainText = ""
        return copy
    }

    /// La note avec son contenu lisible, telle qu'elle est en mémoire pendant qu'on l'édite. Ne l'enregistre pas en l'état.
    public func opened(with key: SymmetricKey) throws -> Note {
        guard isLocked else { return self }
        var copy = self
        copy.blocks = try NoteCipher.open(blocks, with: key)
        copy.plainText = NoteContent.plainText(of: copy.blockList)
        return copy
    }

    /// Vrai si une case de la note est liée à une tâche. Une telle note ne se verrouille pas (décision D95) : la tâche garde
    /// son titre en clair dans l'onglet Tâches.
    public var hasLinkedTasks: Bool {
        !isLocked && blockList.contains { $0.taskId != nil }
    }
}
