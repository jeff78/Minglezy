import Foundation
import SwiftUI
import MinglezyKit

@MainActor
class TaskDetailViewModel: ObservableObject {
    @Published var task: TaskItem?
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchTask(id: UUID) async {
        isLoading = true
        defer { isLoading = false }
        
        // Dummy fetch
        if let taskId = id {
            self.task = TaskItem(title: "Chargement de la tâche \(taskId)", priority: .medium)
        }
    }
}
