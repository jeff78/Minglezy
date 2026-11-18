import Foundation
import SwiftUI
import Combine

enum MinglezyModule: String, CaseIterable, Identifiable {
    case folders = "Dossiers"
    case notes = "Notes"
    case tasks = "Tâches"
    case search = "Recherche"
    
    var id: String { self.rawValue }
    
    var icon: String {
        switch self {
        case .folders: "folder.fill"
        case .notes: "note.text"
        case .tasks: "checkmark.circle.fill"
        case .search: "magnifyingglass"
        }
    }
}

enum SelectedItem: Identifiable {
    case folder(UUID)
    case note(UUID)
    case task(UUID)
    case none
    
    var id: String {
        switch self {
        case .folder(let id): return "folder_\(id.uuidString)"
        case .note(let id): return "note_\(id.uuidString)"
        case .task(let id): return "task_\(id.uuidString)"
        case .none: return ""
        }
    }
}

@MainActor
final class NavigationManager: ObservableObject {
    @Published var selectedModule: MinglezyModule? = .folders
    @Published var selectedItem: SelectedItem? = .none
    
    init() {}
}
