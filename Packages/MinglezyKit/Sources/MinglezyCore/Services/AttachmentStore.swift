import CryptoKit
import Foundation
import Synchronization

/// Fichiers des pièces jointes, rangés dans le conteneur de l'app.
///
/// Un fichier s'appelle `identifiant.extension`. Les images sont toujours en `.jpg` (décision D12) ; les autres pièces
/// jointes (vidéos, sons, PDF, fichiers) gardent l'extension de leur fichier d'origine, dont le système a besoin pour les
/// ouvrir. Le nom se retrouve à partir de l'identifiant seul, sans passer par la base : le magasin garde en mémoire la liste
/// des fichiers du dossier, lue une fois, puis tenue à jour par ses propres écritures.
///
/// Les fichiers d'une note verrouillée sont chiffrés (`AttachmentCipher`, décision D129). Le magasin les lit avec les clés que le
/// mot de passe a ouvertes (`setOpenKeys`) : `data(for:)` et `readableURL(for:)` rendent leur contenu lisible, `fileURL(for:)` rend
/// toujours le fichier tel qu'il est rangé, chiffré ou non, pour la synchronisation.
public final class AttachmentStore: Sendable {
    public let directory: URL
    /// Le nom de fichier de chaque identifiant. `nil` tant que le dossier n'a pas été lu.
    private let index = Mutex<[UUID: String]?>(nil)
    /// Les clés des notes déverrouillées. Vide quand les notes sont verrouillées.
    private let openKeys = Mutex<[SymmetricKey]>([])
    /// Les copies lisibles des fichiers chiffrés, effacées dès que les notes se verrouillent. Un dossier par magasin.
    public let openedDirectory: URL

    public init(directory: URL) {
        self.directory = directory
        self.openedDirectory = Self.openedRoot.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    }

    /// Le dossier temporaire des copies lisibles. Il est hors des sauvegardes, et vidé au lancement (`removeLeftoverOpenedFiles`).
    static let openedRoot = FileManager.default.temporaryDirectory.appending(path: "Ouvertes", directoryHint: .isDirectory)

    /// Efface les copies lisibles laissées par un lancement précédent (l'app arrêtée pendant qu'une note était ouverte).
    public static func removeLeftoverOpenedFiles() {
        try? FileManager.default.removeItem(at: openedRoot)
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

    /// - Parameter key: la clé d'une note verrouillée. Le fichier est alors chiffré avant d'être écrit : il n'est jamais sur le
    ///   disque en clair.
    ///   Un fichier déjà chiffré qu'on remplace (un dessin repris) reste chiffré avec sa clé, même sans `key`.
    public func write(_ data: Data, id: UUID, fileExtension: String = "jpg", sealedWith key: SymmetricKey? = nil) throws {
        let key = try key ?? sealingKey(of: id)
        try prepare(id: id, fileExtension: fileExtension)
        let name = Self.name(id: id, fileExtension: fileExtension)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
            options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        let stored = try key.map { try AttachmentCipher.seal(data, key: $0) } ?? data
        try stored.write(to: directory.appending(path: name), options: options)
        try? FileManager.default.removeItem(at: openedDirectory.appending(path: name))
        remember(id: id, name: name)
    }

    /// Prend un fichier déjà sur le disque, sans le lire en mémoire : une vidéo peut peser des dizaines de Mo.
    /// `move` déplace le fichier (un enregistrement ou une copie temporaire), sinon il est copié.
    /// `key`, la clé d'une note verrouillée : le fichier est chiffré en arrivant, sans copie en clair dans le magasin.
    public func adopt(fileAt source: URL, id: UUID, fileExtension: String, move: Bool, sealedWith key: SymmetricKey? = nil) throws {
        try prepare(id: id, fileExtension: fileExtension)
        let name = Self.name(id: id, fileExtension: fileExtension)
        let destination = directory.appending(path: name)
        let manager = FileManager.default
        if manager.fileExists(atPath: destination.path(percentEncoded: false)) {
            try manager.removeItem(at: destination)
        }
        if let key {
            try AttachmentCipher.seal(fileAt: source, to: destination, key: key)
            if move { try? manager.removeItem(at: source) }
        } else if move {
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
        // Le fichier d'une note verrouillée reste chiffré, avec la même clé.
        if let key = try sealingKey(of: id) {
            try AttachmentCipher.seal(fileAt: source, to: staging, key: key)
            _ = try manager.replaceItemAt(destination, withItemAt: staging)
            try? manager.removeItem(at: openedDirectory.appending(path: name))
            return
        }
        try manager.copyItem(at: source, to: staging)
        #if os(iOS)
            try? manager.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: staging.path(percentEncoded: false)
            )
        #endif
        _ = try manager.replaceItemAt(destination, withItemAt: staging)
    }

    /// Le contenu lisible du fichier : déchiffré s'il appartient à une note verrouillée, avec une clé ouverte. `nil` si le fichier
    /// manque, ou s'il est chiffré et que les notes sont verrouillées.
    public func data(for id: UUID) -> Data? {
        guard fileExists(id: id), let raw = try? Data(contentsOf: fileURL(for: id)) else { return nil }
        guard AttachmentCipher.isSealed(header: raw) else { return raw }
        let keys = openKeys.withLock { $0 }
        let print = Data(raw[raw.startIndex + 5..<raw.startIndex + 13])
        guard let key = keys.first(where: { AttachmentCipher.fingerprint(of: $0) == print }) else { return nil }
        return try? AttachmentCipher.open(raw, key: key)
    }

    public func remove(id: UUID) {
        let name = withIndex { $0[id] }
        guard let name else { return }
        try? FileManager.default.removeItem(at: directory.appending(path: name))
        try? FileManager.default.removeItem(at: openedDirectory.appending(path: name))
        index.withLock { $0?[id] = nil }
    }

    // MARK: - Fichiers chiffrés (D129)

    /// Vrai si le fichier de cette pièce jointe est chiffré.
    public func isSealed(id: UUID) -> Bool {
        fileExists(id: id) && AttachmentCipher.isSealed(fileAt: fileURL(for: id))
    }

    /// Donne au magasin les clés des notes déverrouillées. Sans clé, les copies lisibles sont effacées.
    public func setOpenKeys(_ keys: [SymmetricKey]) {
        openKeys.withLock { $0 = keys }
        if keys.isEmpty { forgetOpenedFiles() }
    }

    /// Efface les copies lisibles des fichiers chiffrés.
    public func forgetOpenedFiles() {
        try? FileManager.default.removeItem(at: openedDirectory)
        // Un export ou une annotation d'une note ouverte sont aussi en clair : ils partent avec les copies déchiffrées (D147).
        let temporary = FileManager.default.temporaryDirectory
        for name in ["Exports", "Annotations"] {
            try? FileManager.default.removeItem(at: temporary.appending(path: name, directoryHint: .isDirectory))
        }
    }

    /// L'adresse d'un fichier qu'on peut lire : celle du magasin pour un fichier en clair, une copie déchiffrée pour un fichier chiffré.
    /// La copie est faite une fois, puis gardée jusqu'au verrouillage. `nil` si le fichier manque ou si aucune clé ouverte ne l'ouvre.
    public func readableURL(for id: UUID) -> URL? {
        guard fileExists(id: id) else { return nil }
        let source = fileURL(for: id)
        guard AttachmentCipher.isSealed(fileAt: source) else { return source }
        guard let key = AttachmentCipher.key(opening: source, among: openKeys.withLock({ $0 })) else { return nil }
        let copy = openedDirectory.appending(path: fileName(for: id))
        let manager = FileManager.default
        if let copied = Self.modificationDate(of: copy), let original = Self.modificationDate(of: source), copied >= original {
            return copy
        }
        do {
            try manager.createDirectory(at: openedDirectory, withIntermediateDirectories: true)
            try AttachmentCipher.open(fileAt: source, to: copy, key: key)
            return copy
        } catch {
            try? manager.removeItem(at: copy)
            return nil
        }
    }

    /// Chiffre en place le fichier de cette pièce jointe. Sans effet s'il manque ou s'il est déjà chiffré.
    /// - Returns: vrai si le fichier vient d'être chiffré.
    @discardableResult
    public func seal(id: UUID, with key: SymmetricKey) throws -> Bool {
        guard fileExists(id: id) else { return false }
        let source = fileURL(for: id)
        guard !AttachmentCipher.isSealed(fileAt: source) else { return false }
        try exchange(id: id) { staging in try AttachmentCipher.seal(fileAt: source, to: staging, key: key) }
        return true
    }

    /// Remet en clair le fichier de cette pièce jointe, avec la clé ouverte qui l'a chiffré. Sans effet s'il n'est pas chiffré.
    /// - Returns: vrai si le fichier vient d'être déchiffré.
    /// - Parameter extraKey: une clé à essayer en plus des clés ouvertes (celle de la note dont on retire le verrou).
    @discardableResult
    public func unseal(id: UUID, extraKey: SymmetricKey? = nil) throws -> Bool {
        guard fileExists(id: id) else { return false }
        let source = fileURL(for: id)
        guard AttachmentCipher.isSealed(fileAt: source) else { return false }
        let candidates = (extraKey.map { [$0] } ?? []) + openKeys.withLock { $0 }
        guard let key = AttachmentCipher.key(opening: source, among: candidates) else {
            throw AttachmentCipher.Failure.noKey
        }
        try exchange(id: id) { staging in try AttachmentCipher.open(fileAt: source, to: staging, key: key) }
        return true
    }

    /// Écrit le nouveau contenu à côté du fichier, puis l'échange d'un coup : une coupure laisse l'ancien intact.
    private func exchange(id: UUID, writing: (URL) throws -> Void) throws {
        let manager = FileManager.default
        let destination = fileURL(for: id)
        let staging = directory.appending(path: ".chiffrement-\(UUID().uuidString)")
        defer { try? manager.removeItem(at: staging) }
        try writing(staging)
        _ = try manager.replaceItemAt(destination, withItemAt: staging)
        try? manager.removeItem(at: openedDirectory.appending(path: fileName(for: id)))
    }

    private static func modificationDate(of url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    /// La clé ouverte qui a chiffré ce fichier, `nil` s'il est en clair. Lève `noKey` s'il est chiffré et qu'aucune clé ne l'ouvre.
    private func sealingKey(of id: UUID) throws -> SymmetricKey? {
        let source = fileURL(for: id)
        guard AttachmentCipher.isSealed(fileAt: source) else { return nil }
        guard let key = AttachmentCipher.key(opening: source, among: openKeys.withLock({ $0 })) else {
            throw AttachmentCipher.Failure.noKey
        }
        return key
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
