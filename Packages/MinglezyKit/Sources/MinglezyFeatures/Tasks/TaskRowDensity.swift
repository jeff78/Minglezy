import SwiftUI

/// La place que prend une ligne de tâche (D106). Le choix est dans le menu « … » de l'onglet Tâches (D132) et vaut partout où les tâches sont listées.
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
