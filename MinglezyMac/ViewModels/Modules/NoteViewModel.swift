import Foundation
import SwiftUI
import MinglezyKit

@MainActor
class NoteViewModel: ObservableObject {
    @Published var notes: [Note] = []
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchNotes() async {
        isLoading = true
        defer { isLoading = false }
        
        do {
            self.notes = await dataService.fetchNotes()
        } catch {
            print("Error fetching notes: \(error)")
        }
    }
}
