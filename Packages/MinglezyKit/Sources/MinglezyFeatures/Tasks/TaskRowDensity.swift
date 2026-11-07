import SwiftUI

/// La place que prend une ligne de tâche (D106). Le choix est dans les réglages et vaut partout où les tâches sont listées.
public enum TaskRowDensity: String, CaseIterable, Identifiable, Sendable {
    /// Le titre sur deux lignes au plus, l'échéance, la liste et la note d'origine chacune sur sa ligne.
    case comfortable
    /// Le titre sur une ligne, l'échéance et la liste à sa droite, sans la note d'origine.
    case compact

    public var id: String { rawValue }

    public static let key = "taskRowDensity"
    /// La taille de départ (D108) : compacte.
    public static let standard = TaskRowDensity.compact
}

/// Le choix de la taille des lignes de tâche, dans les réglages.
struct TaskRowDensitySection: View {
    @AppStorage(TaskRowDensity.key) private var density = TaskRowDensity.standard

    var body: some View {
        Section {
            Picker(selection: $density) {
                Text("Confortable", bundle: .module).tag(TaskRowDensity.comfortable)
                Text("Compact", bundle: .module).tag(TaskRowDensity.compact)
            } label: {
                Text("Taille des tâches", bundle: .module)
            }
            .accessibilityIdentifier("settings.taskDensity")
        } header: {
            Text("Tâches", bundle: .module)
        } footer: {
            Text(
                "En compact, chaque tâche tient sur une seule ligne. Son échéance est à droite du titre et la note d'où elle vient n'est plus écrite.",
                bundle: .module
            )
        }
    }
}
