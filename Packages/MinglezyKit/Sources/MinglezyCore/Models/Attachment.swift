import Foundation
import GRDB

/// Image rattachée à une note. Le fichier vit dans le conteneur de l'app.
public struct Attachment: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: UUID
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
    public var noteId: UUID
    public var localFileName: String
    public var mimeType: String
    public var width: Int?
    public var height: Int?

    public init(
        id: UUID = UUID(),
        noteId: UUID,
        localFileName: String,
        mimeType: String,
        width: Int? = nil,
        height: Int? = nil,
        now: Date = .now
    ) {
        self.id = id
        self.createdAt = now
        self.updatedAt = now
        self.deletedAt = nil
        self.noteId = noteId
        self.localFileName = localFileName
        self.mimeType = mimeType
        self.width = width
        self.height = height
    }
}

extension Attachment: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "attachment"
}
