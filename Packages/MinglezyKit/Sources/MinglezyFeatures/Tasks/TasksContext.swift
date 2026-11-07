import MinglezyCore
import Observation
import SwiftUI

/// Ce que l'utilisateur regarde dans l'onglet Tâches, pour que le bouton plus crée la tâche là où il se trouve.
///
/// Dans le calendrier, la tâche neuve a l'échéance du jour touché. Avec un espace choisi dans les puces,
/// elle est rangée dans cet espace, sinon elle disparaîtrait de la liste dès sa création.
/// Le bouton plus lit ces valeurs au moment de l'appui, donc aucune vue n'a besoin de les observer.
@MainActor
@Observable
public final class TasksContext {
    /// Le jour touché dans le calendrier, `nil` tant que la liste est affichée.
    public var calendarDay: Date?
    /// L'espace choisi dans les puces, `nil` pour toutes les tâches ou celles sans espace.
    public var folderId: UUID?

    public init() {}

    /// Une tâche neuve, posée là où l'utilisateur regarde.
    public func newTask() -> TaskItem {
        TaskItem(dueAt: calendarDay, spaceId: folderId)
    }
}

/// L'affichage de l'onglet Tâches (liste ou calendrier), retenu d'un lancement à l'autre.
public enum TasksViewMode {
    public static let key = "tasksShowsCalendar"
    /// L'onglet Tâches s'ouvre d'abord sur le calendrier (D108).
    public static let standardShowsCalendar = true

    /// Revient à l'affichage de départ. Les tests d'interface (`-reset-data`) le fixent à la liste (voir `DisplayDefaults`).
    public static func reset(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key)
        CalendarStyle.reset(defaults: defaults)
    }
}
