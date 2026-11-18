import Foundation
import SwiftUI
import MinglezyCore

@MainActor
class TaskViewModel: ObservableObject {
    @Published var tasks: [TaskItem] = []
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchTasks() async {
        isLoading = true
        defer { isLoading = false }
        
        self.tasks = await dataService.fetchTasks()
    }
}
