import Foundation

/// Lit l'adresse qu'un utilisateur tape ou colle pour ajouter un lien à une note (décision D84).
public enum LinkAddress {
    /// L'adresse web correspondant au texte, ou `nil` si ce n'en est pas une. Sans schéma, `https://` est ajouté.
    /// Seuls `http` et `https` sont acceptés : un lien d'une note ne doit pas lancer une autre app à son insu.
    public static func url(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: \.isWhitespace) else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: candidate), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            let host = url.host(percentEncoded: false), !host.isEmpty, host.contains(".") || host == "localhost",
            // « mailto:a@b.fr » ne doit pas devenir un lien vers b.fr, et un nom d'utilisateur dans l'adresse cache souvent la vraie.
            url.user == nil, url.password == nil
        else { return nil }
        return url
    }

    /// Le nom de site à montrer sous un lien : l'hôte, sans « www. ».
    public static func displayHost(of url: URL) -> String {
        let host = url.host(percentEncoded: false) ?? url.absoluteString
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
