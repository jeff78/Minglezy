import Foundation
import SwiftUI
import MinglezyCore

@MainActor
class TaskDetailViewModel: ObservableObject {
    @Published var task: TaskItem?
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchTask(id: UUID) async {
        isLoading = true
        defer { isLoading = false }
        
        // Données d'essai, en attendant la base de données.
        self.task = TaskItem(title: "Tâche \(id.uuidString.prefix(8))", priority: .medium)
    }
}
