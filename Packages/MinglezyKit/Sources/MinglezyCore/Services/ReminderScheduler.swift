import Foundation
import UserNotifications

/// Programme les notifications locales des rappels de tâches.
/// Tout se passe sur l'appareil, sans réseau.
public protocol ReminderScheduling: Sendable {
    /// Demande l'autorisation d'envoyer des notifications. Le système n'affiche sa fenêtre
    /// qu'à la première demande. Renvoie `true` si les notifications sont autorisées.
    func requestPermission() async -> Bool

    /// Vrai si l'utilisateur a refusé les notifications : la fenêtre du système ne s'affichera plus.
    func isPermissionDenied() async -> Bool

    /// Aligne la notification programmée sur l'état actuel de la tâche. Appelé après chaque
    /// enregistrement : la notification est remplacée, ou retirée si elle n'a plus lieu d'être.
    func sync(_ task: TaskItem) async
}

/// Quand une tâche doit-elle sonner ? Logique pure, testée sans le système.
public enum ReminderPlan {
    /// La date de la notification, ou `nil` si la tâche n'en a pas besoin : terminée, supprimée,
    /// sans rappel, ou avec un rappel déjà passé.
    public static func fireDate(for task: TaskItem, now: Date = .now) -> Date? {
        guard task.deletedAt == nil, task.status == .todo, let reminder = task.reminderAt, reminder > now else {
            return nil
        }
        return reminder
    }
}

/// Planificateur réel, branché sur le centre de notifications du système.
public final class SystemReminderScheduler: ReminderScheduling {
    public init() {}

    private var center: UNUserNotificationCenter { .current() }

    public func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public func isPermissionDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    public func sync(_ task: TaskItem) async {
        let identifier = task.id.uuidString
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let fireDate = ReminderPlan.fireDate(for: task) else { return }

        let content = UNMutableNotificationContent()
        content.title = task.title
        content.sound = .default
        content.userInfo = ["taskId": identifier]

        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }
}

/// Planificateur qui ne fait rien, pour les aperçus et les tests qui n'ont pas besoin de notifications.
public struct NoReminderScheduler: ReminderScheduling {
    public init() {}
    public func requestPermission() async -> Bool { true }
    public func isPermissionDenied() async -> Bool { false }
    public func sync(_ task: TaskItem) async {}
}
