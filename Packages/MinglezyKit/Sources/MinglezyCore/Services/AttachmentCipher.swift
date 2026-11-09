import CryptoKit
import Foundation

/// Le chiffrement des fichiers joints à une note verrouillée (décision D129, jalon 4 de D95).
///
/// Un fichier chiffré commence par un en-tête de 17 octets : `MZLA`, la version (1), l'empreinte de la clé (8 octets) et la taille
/// des morceaux (4 octets). Viennent ensuite les morceaux, chiffrés chacun avec AES-GCM (nonce de 12 octets, texte, étiquette de
/// 16 octets). Chaque morceau est lié à l'en-tête, à son rang et au fait d'être le dernier : un morceau déplacé, retiré ou ajouté
/// fait échouer la lecture. Une vidéo de plusieurs centaines de Mo se chiffre donc sans jamais tenir en mémoire.
///
/// La clé est celle de la note (`NoteLockService`) : un fichier reçu d'iCloud s'ouvre sur tous les appareils qui ont le mot de passe.
/// L'empreinte permet de choisir la bonne clé sans essayer de déchiffrer. Elle est tirée de la clé par SHA-256 et ne la révèle pas.
public enum AttachmentCipher {
    public enum Failure: Error, Equatable {
        case notSealed
        case unreadable
        case noKey
    }

    static let magic = Data("MZLA".utf8)
    static let version: UInt8 = 1
    static let headerLength = 17
    public static let defaultChunkSize = 1 << 20
    private static let tagAndNonce = 28

    // MARK: - Reconnaître

    /// L'empreinte de la clé : les 8 premiers octets d'un SHA-256 de la clé et d'un libellé propre à Minglezy.
    public static func fingerprint(of key: SymmetricKey) -> Data {
        var hasher = SHA256()
        hasher.update(data: Data("minglezy.attachment.key.v1".utf8))
        key.withUnsafeBytes { hasher.update(bufferPointer: $0) }
        return Data(hasher.finalize().prefix(8))
    }

    /// Vrai si ces premiers octets sont ceux d'un fichier chiffré par Minglezy.
    public static func isSealed(header: Data) -> Bool {
        header.count >= headerLength && header.prefix(4) == magic && header[header.startIndex + 4] == version
    }

    public static func isSealed(fileAt url: URL) -> Bool {
        guard let header = readHeader(of: url) else { return false }
        return isSealed(header: header)
    }

    /// L'empreinte de la clé qui a chiffré ce fichier, `nil` s'il n'est pas chiffré.
    public static func keyFingerprint(ofFileAt url: URL) -> Data? {
        guard let header = readHeader(of: url), isSealed(header: header) else { return nil }
        return Data(header[header.startIndex + 5..<header.startIndex + 13])
    }

    /// La clé, parmi celles-ci, qui a chiffré ce fichier.
    public static func key(opening url: URL, among keys: [SymmetricKey]) -> SymmetricKey? {
        guard let print = keyFingerprint(ofFileAt: url) else { return nil }
        return keys.first { fingerprint(of: $0) == print }
    }

    // MARK: - Fichiers

    /// Chiffre `source` dans `destination`, morceau par morceau. `destination` est remplacé s'il existe.
    public static func seal(fileAt source: URL, to destination: URL, key: SymmetricKey, chunkSize: Int = defaultChunkSize) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        let output = try makeOutput(at: destination)
        defer { try? output.close() }
        let header = makeHeader(key: key, chunkSize: chunkSize)
        try output.write(contentsOf: header)
        var index: UInt64 = 0
        var current = try input.read(upToCount: chunkSize) ?? Data()
        while true {
            let next = current.count < chunkSize ? Data() : (try input.read(upToCount: chunkSize) ?? Data())
            let isFinal = next.isEmpty
            try output.write(contentsOf: try sealChunk(current, header: header, index: index, isFinal: isFinal, key: key))
            if isFinal { break }
            current = next
            index += 1
        }
    }

    /// Déchiffre `source` dans `destination`. Une mauvaise clé, un fichier tronqué ou modifié lève `unreadable`.
    public static func open(fileAt source: URL, to destination: URL, key: SymmetricKey) throws {
        let input = try FileHandle(forReadingFrom: source)
        defer { try? input.close() }
        guard let header = try input.read(upToCount: headerLength), isSealed(header: header) else { throw Failure.notSealed }
        let chunkSize = try validatedChunkSize(header: header, key: key)
        let output = try makeOutput(at: destination)
        var finished = false
        defer { try? output.close() }
        do {
            var index: UInt64 = 0
            var current = try input.read(upToCount: chunkSize + tagAndNonce) ?? Data()
            while true {
                let next = try input.read(upToCount: chunkSize + tagAndNonce) ?? Data()
                let isFinal = next.isEmpty
                try output.write(contentsOf: try openChunk(current, header: header, index: index, isFinal: isFinal, key: key))
                if isFinal { break }
                current = next
                index += 1
            }
            finished = true
        } catch {
            if !finished { try? FileManager.default.removeItem(at: destination) }
            throw Failure.unreadable
        }
    }

    // MARK: - En mémoire

    public static func seal(_ data: Data, key: SymmetricKey, chunkSize: Int = defaultChunkSize) throws -> Data {
        let header = makeHeader(key: key, chunkSize: chunkSize)
        var result = header
        var start = data.startIndex
        var index: UInt64 = 0
        repeat {
            let end = min(start + chunkSize, data.endIndex)
            let isFinal = end == data.endIndex
            result.append(try sealChunk(data[start..<end], header: header, index: index, isFinal: isFinal, key: key))
            start = end
            index += 1
        } while start < data.endIndex
        return result
    }

    public static func open(_ sealed: Data, key: SymmetricKey) throws -> Data {
        guard isSealed(header: sealed) else { throw Failure.notSealed }
        let header = Data(sealed.prefix(headerLength))
        let chunkSize = try validatedChunkSize(header: header, key: key)
        var result = Data()
        var start = sealed.startIndex + headerLength
        var index: UInt64 = 0
        do {
            repeat {
                let end = min(start + chunkSize + tagAndNonce, sealed.endIndex)
                let isFinal = end == sealed.endIndex
                result.append(try openChunk(sealed[start..<end], header: header, index: index, isFinal: isFinal, key: key))
                start = end
                index += 1
            } while start < sealed.endIndex
        } catch {
            throw Failure.unreadable
        }
        return result
    }

    // MARK: - Intérieur

    private static func readHeader(of url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: headerLength)
    }

    private static func makeHeader(key: SymmetricKey, chunkSize: Int) -> Data {
        var header = magic
        header.append(version)
        header.append(fingerprint(of: key))
        withUnsafeBytes(of: UInt32(chunkSize).bigEndian) { header.append(contentsOf: $0) }
        return header
    }

    private static func validatedChunkSize(header: Data, key: SymmetricKey) throws -> Int {
        guard Data(header[header.startIndex + 5..<header.startIndex + 13]) == fingerprint(of: key) else { throw Failure.unreadable }
        let size = header[header.startIndex + 13..<header.startIndex + 17].reduce(0) { ($0 << 8) | Int($1) }
        guard size > 0, size <= 64 << 20 else { throw Failure.unreadable }
        return size
    }

    private static func associatedData(header: Data, index: UInt64, isFinal: Bool) -> Data {
        var data = header
        withUnsafeBytes(of: index.bigEndian) { data.append(contentsOf: $0) }
        data.append(isFinal ? 1 : 0)
        return data
    }

    private static func sealChunk(_ chunk: Data, header: Data, index: UInt64, isFinal: Bool, key: SymmetricKey) throws -> Data {
        let box = try AES.GCM.seal(chunk, using: key, authenticating: associatedData(header: header, index: index, isFinal: isFinal))
        guard let combined = box.combined else { throw Failure.unreadable }
        return combined
    }

    private static func openChunk(_ chunk: Data, header: Data, index: UInt64, isFinal: Bool, key: SymmetricKey) throws -> Data {
        let box = try AES.GCM.SealedBox(combined: chunk)
        return try AES.GCM.open(box, using: key, authenticating: associatedData(header: header, index: index, isFinal: isFinal))
    }

    private static func makeOutput(at url: URL) throws -> FileHandle {
        let manager = FileManager.default
        if manager.fileExists(atPath: url.path(percentEncoded: false)) { try manager.removeItem(at: url) }
        var attributes: [FileAttributeKey: Any] = [:]
        #if os(iOS)
            attributes[.protectionKey] = FileProtectionType.completeUntilFirstUserAuthentication
        #endif
        guard manager.createFile(atPath: url.path(percentEncoded: false), contents: nil, attributes: attributes) else {
            throw CocoaError(.fileWriteUnknown)
        }
        return try FileHandle(forWritingTo: url)
    }
}
