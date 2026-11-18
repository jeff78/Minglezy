import Foundation
import SwiftUI
import MinglezyCore

@MainActor
class NoteDetailViewModel: ObservableObject {
    @Published var note: Note?
    @Published var isLoading = false
    
    private let dataService = DataService.shared
    
    func fetchNote(id: UUID) async {
        isLoading = true
        defer { isLoading = false }
        
        if let fetchedNote = await dataService.fetchNote(id: id) {
            self.note = fetchedNote
        }
    }
}
