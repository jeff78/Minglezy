import SwiftUI

/// Liste des tâches (contenu au jalon 2).
public struct TasksView: View {
    public init() {}

    public var body: some View {
        ContentUnavailableView {
            Label {
                Text("Aucune tâche", bundle: .module)
            } icon: {
                Image(systemName: "checklist")
            }
        } description: {
            Text("Les tâches que vous créez apparaîtront ici avec leur échéance.", bundle: .module)
        }
        .navigationTitle(Text("Tâches", bundle: .module))
    }
}

#Preview {
    NavigationStack { TasksView() }
}
