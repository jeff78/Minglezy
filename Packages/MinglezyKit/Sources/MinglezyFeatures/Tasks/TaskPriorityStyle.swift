import MinglezyCore
import SwiftUI

/// La priorité se voit sur la case d'une tâche ouverte, comme dans Todoist et Things (D144) : rouge pour haute, orange pour
/// moyenne, couleur d'accent pour basse, gris sans priorité. Remplace les « ! » de Rappels (D135).
///
/// Le trait s'épaissit avec la priorité : le niveau ne tient pas qu'à la couleur, ce qui compte pour qui distingue mal
/// l'orange du rouge. VoiceOver dit le nom de la priorité avec la tâche.
extension TaskItem.Priority {
    var checkboxColor: Color {
        switch self {
        case .high: .red
        case .medium: .orange
        case .low: .accentColor
        case .unset: .secondary
        }
    }

    var checkboxWeight: Font.Weight {
        switch self {
        case .high: .heavy
        case .medium: .bold
        case .low: .semibold
        case .unset: .regular
        }
    }
}

/// Le cercle d'une priorité, dans l'éditeur et le filtre : on apprend sa couleur là où on la choisit.
struct PriorityCircle: View {
    let priority: TaskItem.Priority

    var body: some View {
        Image(systemName: "circle")
            .fontWeight(priority.checkboxWeight)
            .foregroundStyle(priority.checkboxColor)
            .accessibilityHidden(true)
    }
}
