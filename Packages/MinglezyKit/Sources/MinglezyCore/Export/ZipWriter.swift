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

        let header = Self.localHeader(for: entry)
        try write(header)
        try write(stored)
        entries.append(entry)
    }

    /// Ajoute un fichier du disque tel quel, sans le charger en mémoire : une vidéo peut peser des dizaines de Mo.
    /// Il est stocké sans compression, car vidéos, sons, PDF et photos sont déjà compressés. Le fichier est lu deux fois,
    /// une pour la somme de contrôle que l'en-tête doit porter, une pour l'écrire.
    public func add(path: String, fileAt source: URL) throws {
        guard entries.count < 65_535 else { throw ZipError.tooManyEntries }
        let size = try source.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size < 0xFFFF_FFFF, position + UInt64(size) < 0xFFFF_FFFF else { throw ZipError.tooLarge }

        let chunkSize = 1 << 20
        var crc = CRC32.initial
        let reader = try FileHandle(forReadingFrom: source)
        defer { try? reader.close() }
        while let chunk = try reader.read(upToCount: chunkSize), !chunk.isEmpty {
            crc = CRC32.update(crc, with: chunk)
        }
        try reader.seek(toOffset: 0)

        let (dosTime, dosDate) = Self.dosDateTime(modified)
        let entry = Entry(
            name: path,
            crc: CRC32.finish(crc),
            compressedSize: UInt32(size),
            uncompressedSize: UInt32(size),
            method: 0,
            offset: UInt32(position),
            dosTime: dosTime,
            dosDate: dosDate
        )
        try write(Self.localHeader(for: entry))
        var written = 0
        while let chunk = try reader.read(upToCount: chunkSize), !chunk.isEmpty {
            try write(chunk)
            written += chunk.count
        }
        // Un fichier qui change pendant la lecture donnerait une archive illisible : mieux vaut échouer.
        guard written == size else { throw ZipError.tooLarge }
        entries.append(entry)
    }

    private static func localHeader(for entry: Entry) -> Data {
        var header = Data()
        header.append(le: UInt32(0x0403_4B50))
        header.append(le: UInt16(20))  // version nécessaire
        header.append(le: UInt16(0x0800))  // bit 11 : noms en UTF-8
        header.append(le: entry.method)
        header.append(le: entry.dosTime)
        header.append(le: entry.dosDate)
        header.append(le: entry.crc)
        header.append(le: entry.compressedSize)
        header.append(le: entry.uncompressedSize)
        let name = Data(entry.name.utf8)
        header.append(le: UInt16(name.count))
        header.append(le: UInt16(0))  // pas de champ supplémentaire
        header.append(name)
        return header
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
    static func dosDateTime(_ date: Date) -> (time: UInt16, date: UInt16) {
        // Grégorien : avec le calendrier bouddhiste, l'année 2569 ne tient pas sur les 7 bits du format et l'app plantait.
        let parts = ExportDates.gregorian.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = min(max((parts.year ?? 1980) - 1980, 0), 127)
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

    static let initial: UInt32 = 0xFFFF_FFFF

    /// Continue la somme de contrôle avec un morceau de plus. Se termine par `finish`.
    static func update(_ crc: UInt32, with data: Data) -> UInt32 {
        var crc = crc
        data.withUnsafeBytes { buffer in
            for byte in buffer {
                crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
            }
        }
        return crc
    }

    static func finish(_ crc: UInt32) -> UInt32 { crc ^ 0xFFFF_FFFF }

    static func checksum(_ data: Data) -> UInt32 {
        finish(update(initial, with: data))
    }
}

extension Data {
    fileprivate mutating func append<T: FixedWidthInteger>(le value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }
}
