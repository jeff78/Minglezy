import Foundation

/// Fichiers des pièces jointes, rangés dans le conteneur de l'app.
/// Le nom du fichier se déduit de l'identifiant, sans passer par la base.
public final class AttachmentStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public func fileName(for id: UUID) -> String {
        "\(id.uuidString).jpg"
    }

    public func fileURL(for id: UUID) -> URL {
        directory.appending(path: fileName(for: id))
    }

    public func write(_ data: Data, id: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
            options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try data.write(to: fileURL(for: id), options: options)
    }

    public func data(for id: UUID) -> Data? {
        try? Data(contentsOf: fileURL(for: id))
    }

    public func remove(id: UUID) {
        try? FileManager.default.removeItem(at: fileURL(for: id))
    }
}
