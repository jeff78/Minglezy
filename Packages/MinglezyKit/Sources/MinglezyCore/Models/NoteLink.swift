import Foundation

/// Les liens d'une note vers une autre (décision D119).
public enum NoteLink {
    public static let scheme = "minglezy"

    /// L'adresse d'une note : `minglezy://note/<identifiant>`. Elle sert dans l'export Markdown et rouvre la note dans l'app.
    public static func url(for id: UUID) -> URL {
        URL(string: "\(scheme)://note/\(id.uuidString)") ?? URL(fileURLWithPath: "/")
    }

    /// L'identifiant de la note qu'une adresse `minglezy://note/<identifiant>` désigne, `nil` pour toute autre adresse.
    public static func noteId(in url: URL) -> UUID? {
        guard url.scheme == scheme, url.host(percentEncoded: false) == "note" else { return nil }
        return UUID(uuidString: url.lastPathComponent)
    }
}

/// Ce que devient la note visée par un lien.
public enum NoteLinkState: Sendable, Equatable {
    /// La note existe : son titre actuel.
    case available(title: String)
    /// La note est verrouillée : on n'en montre pas le titre.
    case locked
    /// La note n'existe plus, est à la corbeille ou n'est pas sur cet iPhone.
    case missing
}

/// Une note qu'on peut choisir comme cible d'un lien.
public struct NoteLinkCandidate: Sendable, Identifiable, Equatable {
    public var id: UUID
    public var title: String
    public var updatedAt: Date
}
