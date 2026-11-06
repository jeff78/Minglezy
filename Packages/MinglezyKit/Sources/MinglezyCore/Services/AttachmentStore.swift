import Foundation
import Synchronization

/// Fichiers des pièces jointes, rangés dans le conteneur de l'app.
///
/// Un fichier s'appelle `identifiant.extension`. Les images sont toujours en `.jpg` (décision D12) ; les autres pièces
/// jointes (vidéos, sons, PDF, fichiers) gardent l'extension de leur fichier d'origine, dont le système a besoin pour les
/// ouvrir. Le nom se retrouve à partir de l'identifiant seul, sans passer par la base : le magasin garde en mémoire la liste
/// des fichiers du dossier, lue une fois, puis tenue à jour par ses propres écritures.
public final class AttachmentStore: Sendable {
    public let directory: URL
    /// Le nom de fichier de chaque identifiant. `nil` tant que le dossier n'a pas été lu.
    private let index = Mutex<[UUID: String]?>(nil)

    public init(directory: URL) {
        self.directory = directory
    }

    // MARK: - Noms

    /// Le nom du fichier de cette pièce jointe. Pour un fichier inconnu, le nom d'une image (`.jpg`).
    public func fileName(for id: UUID) -> String {
        withIndex { $0[id] } ?? "\(id.uuidString).jpg"
    }

    public func fileURL(for id: UUID) -> URL {
        directory.appending(path: fileName(for: id))
    }

    /// L'extension du fichier de cette pièce jointe (`jpg` pour une image).
    public func fileExtension(for id: UUID) -> String {
        (fileName(for: id) as NSString).pathExtension
    }

    public func fileExists(id: UUID) -> Bool {
        withIndex { $0[id] != nil }
    }

    /// La taille du fichier en octets, `nil` s'il manque.
    public func byteCount(for id: UUID) -> Int? {
        guard fileExists(id: id) else { return nil }
        let values = try? fileURL(for: id).resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize
    }

    /// Une extension utilisable dans un nom de fichier : minuscules et chiffres, 10 caractères au plus. Le reste
    /// (point, barre oblique, espace) est écarté, car l'extension peut venir d'un autre appareil ou d'un fichier choisi.
    public static func sanitizedExtension(_ raw: String, fallback: String = "bin") -> String {
        let cleaned = raw.lowercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }
        let value = String(cleaned.prefix(10))
        return value.isEmpty ? fallback : value
    }

    /// L'extension d'un nom de fichier produit par ce magasin (`identifiant.extension`), ou `nil` si le nom n'est pas de cette forme.
    /// Sert à lire un nom venu d'un autre appareil sans jamais le croire : seul l'identifiant et une extension propre sont gardés.
    public static func extensionOfStoredName(_ name: String, id: UUID) -> String? {
        let prefix = id.uuidString + "."
        guard name.hasPrefix(prefix) else { return nil }
        let rest = String(name.dropFirst(prefix.count))
        // Rien d'autre que des lettres et des chiffres : « ../x » ou « a/b » ne sont pas des extensions.
        guard !rest.isEmpty, rest.count <= 10, rest.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return rest.lowercased()
    }

    // MARK: - Écriture et lecture

    public func write(_ data: Data, id: UUID, fileExtension: String = "jpg") throws {
        try prepare(id: id, fileExtension: fileExtension)
        let name = Self.name(id: id, fileExtension: fileExtension)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
            options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try data.write(to: directory.appending(path: name), options: options)
        remember(id: id, name: name)
    }

    /// Prend un fichier déjà sur le disque, sans le lire en mémoire : une vidéo peut peser des dizaines de Mo.
    /// `move` déplace le fichier (un enregistrement ou une copie temporaire), sinon il est copié.
    public func adopt(fileAt source: URL, id: UUID, fileExtension: String, move: Bool) throws {
        try prepare(id: id, fileExtension: fileExtension)
        let name = Self.name(id: id, fileExtension: fileExtension)
        let destination = directory.appending(path: name)
        let manager = FileManager.default
        if manager.fileExists(atPath: destination.path(percentEncoded: false)) {
            try manager.removeItem(at: destination)
        }
        if move {
            try manager.moveItem(at: source, to: destination)
        } else {
            try manager.copyItem(at: source, to: destination)
        }
        #if os(iOS)
            try? manager.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: destination.path(percentEncoded: false)
            )
        #endif
        remember(id: id, name: name)
    }

    /// Remplace le contenu d'un fichier déjà rangé, sous le même identifiant et la même extension (un PDF annoté). Le nouveau
    /// contenu est d'abord copié à côté, puis échangé d'un coup : un échec ou une coupure laisse l'ancien fichier intact.
    /// Lève une erreur si l'identifiant n'a pas de fichier, pour ne jamais créer une pièce jointe orpheline.
    public func replaceContents(of id: UUID, withFileAt source: URL) throws {
        guard let name = withIndex({ $0[id] }) else { throw CocoaError(.fileNoSuchFile) }
        let manager = FileManager.default
        let destination = directory.appending(path: name)
        // Un nom qui commence par un point n'est jamais pris pour une pièce jointe par la liste du dossier.
        let staging = directory.appending(path: ".remplacement-\(UUID().uuidString)")
        defer { try? manager.removeItem(at: staging) }
        try manager.copyItem(at: source, to: staging)
        #if os(iOS)
            try? manager.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: staging.path(percentEncoded: false)
            )
        #endif
        _ = try manager.replaceItemAt(destination, withItemAt: staging)
    }

    public func data(for id: UUID) -> Data? {
        guard fileExists(id: id) else { return nil }
        return try? Data(contentsOf: fileURL(for: id))
    }

    public func remove(id: UUID) {
        let name = withIndex { $0[id] }
        guard let name else { return }
        try? FileManager.default.removeItem(at: directory.appending(path: name))
        index.withLock { $0?[id] = nil }
    }

    // MARK: - Intérieur

    private static func name(id: UUID, fileExtension: String) -> String {
        "\(id.uuidString).\(sanitizedExtension(fileExtension))"
    }

    /// Crée le dossier, et retire l'ancien fichier de cet identifiant s'il portait une autre extension.
    private func prepare(id: UUID, fileExtension: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let existing = withIndex({ $0[id] }), existing != Self.name(id: id, fileExtension: fileExtension) {
            try? FileManager.default.removeItem(at: directory.appending(path: existing))
        }
    }

    private func remember(id: UUID, name: String) {
        index.withLock { $0?[id] = name }
    }

    /// La liste des fichiers, lue au premier besoin. Un dossier absent donne une liste vide.
    private func withIndex<T>(_ body: ([UUID: String]) -> T) -> T {
        index.withLock { current in
            if current == nil {
                var loaded: [UUID: String] = [:]
                let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
                for name in names {
                    guard let dot = name.firstIndex(of: "."), let id = UUID(uuidString: String(name[..<dot])) else { continue }
                    loaded[id] = name
                }
                current = loaded
            }
            return body(current ?? [:])
        }
    }
}

/// Les limites des pièces jointes (décision D83).
public enum AttachmentLimits {
    /// Au-delà de cette taille, un fichier reste sur l'iPhone qui l'a ajouté : il ne part pas vers iCloud.
    public static let maximumSyncBytes = 100 * 1024 * 1024
}
