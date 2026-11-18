import Foundation
import SwiftUI
import MinglezyCore

@MainActor
class NoteViewModel: ObservableObject {
    @Published var notes: [Note] = []
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchNotes() async {
        isLoading = true
        defer { isLoading = false }
        
        self.notes = await dataService.fetchNotes()
    }
}
