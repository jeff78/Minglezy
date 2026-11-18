import Foundation
import SwiftUI
import MinglezyKit

@MainActor
class FolderViewModel: ObservableObject {
    @Published var folders: [SmartFolder] = []
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchFolders() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            self.folders = await dataService.fetchFolders()
        } catch {
            print("Error fetching folders: \(error)")
        }
    }
}
