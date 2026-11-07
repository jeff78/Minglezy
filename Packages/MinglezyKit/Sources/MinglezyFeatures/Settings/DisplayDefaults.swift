import Foundation

/// Les réglages d'affichage au lancement des tests d'interface (`-reset-data`).
///
/// Les tests repartent de l'affichage d'avant D108 (onglet Tâches en liste, liste de notes, semaine puis mois, points, lignes confortables), pour ne pas
/// dépendre de ce que le simulateur a retenu. Avec `-factory-settings`, ils repartent des vrais choix de départ de l'app.
public enum DisplayDefaults {
    public static func resetForTests(factory: Bool, defaults: UserDefaults = .standard) {
        TasksViewMode.reset(defaults: defaults)
        defaults.removeObject(forKey: SpaceListPreferences.sortKey)
        if factory {
            for key in [CalendarStyle.key, CalendarTaskDisplay.key, TaskRowDensity.key, NoteListPreferences.layoutKey] {
                defaults.removeObject(forKey: key)
            }
        } else {
            defaults.set(false, forKey: TasksViewMode.key)
            defaults.set(CalendarStyle.weekThenMonth.rawValue, forKey: CalendarStyle.key)
            defaults.set(CalendarTaskDisplay.dots.rawValue, forKey: CalendarTaskDisplay.key)
            defaults.set(TaskRowDensity.comfortable.rawValue, forKey: TaskRowDensity.key)
            defaults.set(NoteLayout.list.rawValue, forKey: NoteListPreferences.layoutKey)
        }
    }
}
