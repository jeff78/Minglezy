import Foundation
import SwiftUI
import MinglezyKit

@MainActor
class TaskViewModel: ObservableObject {
    @Published var tasks: [TaskItem] = []
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchTasks() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            self.tasks = await dataService.fetchTasks()
        } catch {
            print("Error fetching tasks: \(error)")
        }
    }
}
