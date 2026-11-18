import Foundation
import MinglezyCore

final class DataService: Sendable {
    static let shared = DataService()
    
    func fetchFolders() async -> [SmartFolder] {
        return [
            SmartFolder(id: UUID(), name: "Work"),
            SmartFolder(id: UUID(), name: "Personal"),
            SmartFolder(id: UUID(), name: "Side Projects")
        ]
    }
    
    func fetchNotes() async -> [Note] {
        return [
            Note(title: "Welcome to Minglezy Mac", blocks: "[]", plainText: "Welcome!", isFavorite: true),
            Note(title: "Meeting Notes", blocks: "[]", plainText: "Meeting notes", isFavorite: false)
        ]
    }
    
    func fetchTasks() async -> [TaskItem] {
        return [
            TaskItem(title: "Buy groceries", priority: .medium),
            TaskItem(title: "Fix bug in Minglezy Mac", priority: .high)
        ]
    }
    
    func fetchNote(id: UUID) async -> Note? {
        // Dummy return
        return Note(title: "Note \(id)", blocks: "[]", plainText: "Content", isFavorite: false)
    }
}
