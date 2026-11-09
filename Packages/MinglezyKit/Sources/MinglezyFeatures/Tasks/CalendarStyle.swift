import SwiftUI

/// La façon dont le calendrier des tâches se présente (D103). Le choix est dans le menu « … » de l'onglet Tâches (D132) et retenu d'un lancement à l'autre.
public enum CalendarStyle: String, CaseIterable, Identifiable, Sendable {
    /// La semaine du jour touché, avec un bouton pour ouvrir le mois : la liste du jour garde presque tout l'écran.
    case weekThenMonth
    /// Le mois ouvert au départ, sans bouton.
    case month

    public var id: String { rawValue }

    public static let key = "calendarStyle"
    /// Le style de départ (D108) : le mois, que le défilement de la liste replie sur la semaine.
    public static let standard = CalendarStyle.month
    /// Vrai quand le mois est ouvert dans le style « Semaine puis mois ». Retenu lui aussi.
    public static let expandedKey = "calendarMonthExpanded"

    /// Revient aux choix d'origine. Les tests d'interface (`-reset-data`) repartent toujours de là.
    public static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: expandedKey)
        defaults.removeObject(forKey: CalendarTaskDisplay.key)
        defaults.removeObject(forKey: TaskRowDensity.key)
    }
}

/// La façon dont les tâches apparaissent dans les cases du calendrier (D105), quel que soit le style.
public enum CalendarTaskDisplay: String, CaseIterable, Identifiable, Sendable {
    /// Un point par tâche : les cases restent basses.
    case dots
    /// Le titre des tâches, écrit dans la case : elle est plus haute.
    case titles

    public var id: String { rawValue }

    public static let key = "calendarTaskDisplay"
    /// L'affichage de départ (D108) : le titre des tâches dans les cases.
    public static let standard = CalendarTaskDisplay.titles

    /// La hauteur d'une case du calendrier.
    var cellHeight: CGFloat { self == .titles ? 60 : 44 }
}
