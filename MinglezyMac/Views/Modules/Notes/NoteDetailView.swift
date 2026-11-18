import SwiftUI
import MinglezyCore

struct NoteDetailView: View {
    @ObservedObject var viewModel: NoteDetailViewModel
    
    var body: some View {
        Group {
            if let note = viewModel.note {
                VStack(alignment: .leading, spacing: 20) {
                    Text(note.title)
                        .font(.largeTitle)
                        .bold()
                    
                    Text(note.plainText)
                        .font(.body)
                    
                    Divider()
                    
                    Text("Blocks: \(note.blocks)")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .padding()
            } else if viewModel.isLoading {
                ProgressView("Chargement de la note...")
            } else {
                Text("Sélectionnez une note pour voir les détails.")
                    .foregroundColor(.secondary)
            }
        }
        .frame(minWidth: 400, minHeight: 400)
    }
}
