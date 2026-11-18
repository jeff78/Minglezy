import SwiftUI
import MinglezyCore

struct TaskDetailView: View {
    @ObservedObject var viewModel: TaskDetailViewModel
    
    var body: some View {
        Group {
            if let task = viewModel.task {
                VStack(alignment: .leading, spacing: 20) {
                    Text(task.title)
                        .font(.largeTitle)
                        .bold()
                    
                    Text(task.details)
                        .font(.body)
                    
                    Divider()
                    
                    HStack {
                        Label("Priorité: \(task.priority)", systemImage: "exclamationmark.triangle")
                        Spacer()
                        Label("Statut: \(task.status.rawValue.capitalized)", systemImage: "checkmark.circle")
                    }
                    .font(.caption)
                    .padding(.top)
                }
                .padding()
            } else if viewModel.isLoading {
                ProgressView("Chargement de la tâche...")
            } else {
                Text("Sélectionnez une tâche pour voir les détails.")
                    .foregroundColor(.secondary)
            }
        }
        .frame(minWidth: 400, minHeight: 400)
    }
}
