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
        switch self.rawValue {
        case "Dossiers": return "folder.40.fill"
        case "Notes": return "note.text"
        case "Tâches": return "checkmark.circle.fill"
        case "Recherche": return "magnifyingglass"
        default: return "app.system"
        }
    }
}

enum SelectedItem: Identifiable {
    case folder(String)
    case note(String)
    case task(String)
    case none
    
    var id: String {
        switch self {
        case .folder(let id): return "folder_\(id)"
        case .note(let id): return "note_\(id)"
        case .task(let id): return "task_\(id)"
        case .none: return ""
        }
    }
}

class NavigationManager: ObservableObject {
    @Published var selectedModule: MinglezyModule? = .folders
    @Published var selectedItem: SelectedItem? = .none
    
    init() {}
}
