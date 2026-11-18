import Foundation
import SwiftUI
import MinglezyCore

@MainActor
class FolderViewModel: ObservableObject {
    @Published var folders: [SmartFolder] = []
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchFolders() async {
        isLoading = true
        defer { isLoading = false }
        
        self.folders = await dataService.fetchFolders()
    }
}
