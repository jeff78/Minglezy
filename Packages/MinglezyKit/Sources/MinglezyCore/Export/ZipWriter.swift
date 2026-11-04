import Compression
import Foundation

/// Écrit une archive ZIP sans dépendance : entrées compressées en deflate (ou stockées telles quelles
/// quand la compression ne gagne rien, comme pour les JPEG), noms en UTF-8.
///
/// Limites du format ZIP classique : 65 535 entrées et 4 Go. Au-delà, l'écriture échoue plutôt que de produire une archive illisible.
public final class ZipWriter {
    public enum ZipError: Error {
        case tooManyEntries
        case tooLarge
    }

    private struct Entry {
        let name: String
        let crc: UInt32
        let compressedSize: UInt32
        let uncompressedSize: UInt32
        let method: UInt16
        let offset: UInt32
        let dosTime: UInt16
        let dosDate: UInt16
    }

    private let handle: FileHandle
    private var entries: [Entry] = []
    private var position: UInt64 = 0
    private let modified: Date

    public init(url: URL, modified: Date = .now) throws {
        FileManager.default.createFile(atPath: url.path(percentEncoded: false), contents: nil)
        handle = try FileHandle(forWritingTo: url)
        self.modified = modified
    }

    /// Ajoute un fichier. `path` utilise des `/`, sans `/` initial.
    public func add(path: String, data: Data) throws {
        guard entries.count < 65_535 else { throw ZipError.tooManyEntries }
        guard data.count < 0xFFFF_FFFF, position < 0xFFFF_FFFF else { throw ZipError.tooLarge }

        let (stored, method) = Self.compressed(data)
        let (dosTime, dosDate) = Self.dosDateTime(modified)
        let entry = Entry(
            name: path,
            crc: CRC32.checksum(data),
            compressedSize: UInt32(stored.count),
            uncompressedSize: UInt32(data.count),
            method: method,
            offset: UInt32(position),
            dosTime: dosTime,
            dosDate: dosDate
        )

        var header = Data()
        header.append(le: UInt32(0x0403_4B50))
        header.append(le: UInt16(20))  // version nécessaire
        header.append(le: UInt16(0x0800))  // bit 11 : noms en UTF-8
        header.append(le: method)
        header.append(le: dosTime)
        header.append(le: dosDate)
        header.append(le: entry.crc)
        header.append(le: entry.compressedSize)
        header.append(le: entry.uncompressedSize)
        let name = Data(path.utf8)
        header.append(le: UInt16(name.count))
        header.append(le: UInt16(0))  // pas de champ supplémentaire
        header.append(name)

        try write(header)
        try write(stored)
        entries.append(entry)
    }

    /// Écrit le répertoire central et ferme le fichier.
    public func finish() throws {
        let directoryStart = position
        for entry in entries {
            var record = Data()
            record.append(le: UInt32(0x0201_4B50))
            record.append(le: UInt16(0x031E))  // créé sous Unix, version 3.0
            record.append(le: UInt16(20))
            record.append(le: UInt16(0x0800))
            record.append(le: entry.method)
            record.append(le: entry.dosTime)
            record.append(le: entry.dosDate)
            record.append(le: entry.crc)
            record.append(le: entry.compressedSize)
            record.append(le: entry.uncompressedSize)
            let name = Data(entry.name.utf8)
            record.append(le: UInt16(name.count))
            record.append(le: UInt16(0))  // champ supplémentaire
            record.append(le: UInt16(0))  // commentaire
            record.append(le: UInt16(0))  // disque
            record.append(le: UInt16(0))  // attributs internes
            record.append(le: UInt32(0o100644 << 16))  // fichier ordinaire rw-r--r--
            record.append(le: entry.offset)
            record.append(name)
            try write(record)
        }
        let directorySize = position - directoryStart
        guard directoryStart < 0xFFFF_FFFF else { throw ZipError.tooLarge }

        var end = Data()
        end.append(le: UInt32(0x0605_4B50))
        end.append(le: UInt16(0))
        end.append(le: UInt16(0))
        end.append(le: UInt16(entries.count))
        end.append(le: UInt16(entries.count))
        end.append(le: UInt32(directorySize))
        end.append(le: UInt32(directoryStart))
        end.append(le: UInt16(0))
        try write(end)
        try handle.close()
    }

    private func write(_ data: Data) throws {
        try handle.write(contentsOf: data)
        position += UInt64(data.count)
    }

    // MARK: - Compression

    /// Les données en deflate si cela les réduit, sinon telles quelles.
    private static func compressed(_ data: Data) -> (Data, UInt16) {
        guard data.count > 64 else { return (data, 0) }
        let capacity = data.count
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { destination -> Int in
            data.withUnsafeBytes { source -> Int in
                guard let target = destination.bindMemory(to: UInt8.self).baseAddress,
                    let input = source.bindMemory(to: UInt8.self).baseAddress
                else { return 0 }
                return compression_encode_buffer(target, capacity, input, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0, written < data.count else { return (data, 0) }
        return (output.prefix(written), 8)
    }

    /// Date et heure au format MS-DOS, en heure locale.
    private static func dosDateTime(_ date: Date) -> (time: UInt16, date: UInt16) {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = max((parts.year ?? 1980) - 1980, 0)
        let dosDate = UInt16(year << 9 | (parts.month ?? 1) << 5 | (parts.day ?? 1))
        let dosTime = UInt16((parts.hour ?? 0) << 11 | (parts.minute ?? 0) << 5 | (parts.second ?? 0) / 2)
        return (dosTime, dosDate)
    }
}

/// Somme de contrôle CRC-32 des entrées ZIP.
enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1
        }
        return value
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFF_FFFF
    }
}

extension Data {
    fileprivate mutating func append<T: FixedWidthInteger>(le value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
