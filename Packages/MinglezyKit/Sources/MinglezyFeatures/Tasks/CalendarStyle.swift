import SwiftUI

/// La façon dont le calendrier des tâches se présente (D103). Le choix est dans les réglages et retenu d'un lancement à l'autre.
public enum CalendarStyle: String, CaseIterable, Identifiable {
    /// La semaine du jour touché, avec un bouton pour ouvrir le mois : la liste du jour garde presque tout l'écran.
    case weekThenMonth
    /// Le mois toujours ouvert, en cases compactes.
    case month
    /// Le mois en grande grille avec les titres, et la liste du jour dans une feuille qu'on monte ou qu'on descend.
    case sheet

    public var id: String { rawValue }

    public static let key = "calendarStyle"
    /// Vrai quand le mois est ouvert dans le style « Semaine puis mois ». Retenu lui aussi.
    public static let expandedKey = "calendarMonthExpanded"

    /// Revient aux choix d'origine. Les tests d'interface (`-reset-data`) repartent toujours de là.
    public static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: expandedKey)
    }
}

/// Le choix du style du calendrier, dans les réglages.
struct CalendarStyleSection: View {
    @AppStorage(CalendarStyle.key) private var style = CalendarStyle.weekThenMonth

    var body: some View {
        Section {
            Picker(selection: $style) {
                Text("Semaine puis mois", bundle: .module).tag(CalendarStyle.weekThenMonth)
                Text("Mois", bundle: .module).tag(CalendarStyle.month)
                Text("Feuille", bundle: .module).tag(CalendarStyle.sheet)
            } label: {
                Text("Affichage", bundle: .module)
            }
            .accessibilityIdentifier("settings.calendarStyle")
        } header: {
            Text("Calendrier", bundle: .module)
        } footer: {
            Text(
                """
                Avec la semaine, la liste du jour garde presque tout l'écran et tu ouvres le mois quand tu en as besoin. \
                Avec le mois, il est ouvert au départ. Dans les deux cas, faire défiler la liste replie le mois sur la semaine, \
                et la tirer vers le bas le rouvre. Avec la feuille, le mois montre le titre des tâches et la liste du jour \
                se monte et se descend en bas de l'écran.
                """,
                bundle: .module
            )
        }
    }
}
