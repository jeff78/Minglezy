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

    /// Reprogramme les rappels de toutes ces tâches d'un coup, en ne gardant que les 64 plus proches (D128). iOS ne garde que 64
    /// notifications locales : sans cela, un rappel perdu pour cette raison ne reviendrait jamais, même quand des places se libèrent.
    /// Appelé au lancement de l'app.
    func refreshAll(_ tasks: [TaskItem]) async
}

extension ReminderScheduling {
    public func refreshAll(_ tasks: [TaskItem]) async {}
}

/// Quand une tâche doit-elle sonner ? Logique pure, testée sans le système.
public enum ReminderPlan {
    /// Le nombre de notifications locales qu'iOS garde en même temps.
    public static let systemLimit = 64

    /// La date de la notification du **premier** rappel, ou `nil` si la tâche n'en a pas besoin : terminée, supprimée,
    /// sans rappel, ou avec un rappel déjà passé.
    public static func fireDate(for task: TaskItem, now: Date = .now) -> Date? {
        guard task.deletedAt == nil, task.status == .todo, let reminder = task.reminderAt, reminder > now else {
            return nil
        }
        return reminder
    }

    /// Les dates de toutes les notifications de la tâche, de la plus proche à la plus lointaine : ni passées, ni en double.
    /// Vide pour une tâche terminée ou supprimée.
    public static func fireDates(for task: TaskItem, now: Date = .now) -> [Date] {
        guard task.deletedAt == nil, task.status == .todo else { return [] }
        var seen = Set<Date>()
        return task.reminders
            .filter { $0 > now }
            .sorted()
            .filter { seen.insert($0).inserted }
    }

    /// L'identifiant de la notification d'un rappel. Le premier garde l'identifiant de la tâche, comme avant D128 : une notification
    /// déjà programmée par une version précédente est remplacée et non doublée.
    public static func identifier(taskId: UUID, index: Int) -> String {
        index == 0 ? taskId.uuidString : "\(taskId.uuidString)#\(index)"
    }

    /// Tous les identifiants possibles d'une tâche, pour retirer ce qui était programmé.
    public static func identifiers(taskId: UUID) -> [String] {
        (0..<TaskItem.maximumReminders).map { identifier(taskId: taskId, index: $0) }
    }

    /// Une notification à programmer.
    public struct Entry: Equatable, Sendable {
        public let taskId: UUID
        public let index: Int
        public let title: String
        public let date: Date
    }

    /// Les notifications à garder quand il y en a trop : les `limit` plus proches de toutes les tâches, dans l'ordre du temps.
    /// À dates égales, l'ordre des tâches est gardé.
    public static func entries(for tasks: [TaskItem], limit: Int = systemLimit, now: Date = .now) -> [Entry] {
        var all: [Entry] = []
        for task in tasks {
            for (index, date) in fireDates(for: task, now: now).enumerated() {
                all.append(Entry(taskId: task.id, index: index, title: task.title, date: date))
            }
        }
        return Array(all.enumerated().sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }.map(\.element).prefix(limit))
    }
}

/// Planificateur réel, branché sur le centre de notifications du système.
///
/// Les demandes passent par une file séquentielle : l'appelant (enregistrement d'une tâche, réception d'iCloud)
/// n'attend jamais le système de notifications, qui peut être lent ou absent. Dans la file, chaque tâche est traitée
/// dans l'ordre pour qu'un retrait ne double jamais un ajout.
public final class SystemReminderScheduler: ReminderScheduling {
    private let queue = ReminderQueue()

    public init() {}

    private var center: UNUserNotificationCenter { .current() }

    public func requestPermission() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    public func isPermissionDenied() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    public func sync(_ task: TaskItem) async {
        await queue.enqueue(.task(task))
    }

    public func refreshAll(_ tasks: [TaskItem]) async {
        await queue.enqueue(.all(tasks))
    }
}

private actor ReminderQueue {
    enum Request: Sendable {
        case task(TaskItem)
        case all([TaskItem])
    }

    private var pending: [Request] = []
    private var isDraining = false

    func enqueue(_ request: Request) {
        pending.append(request)
        guard !isDraining else { return }
        isDraining = true
        Task { await drain() }
    }

    private func drain() async {
        while !pending.isEmpty {
            switch pending.removeFirst() {
            case .task(let task): await Self.schedule(task)
            case .all(let tasks): await Self.scheduleAll(tasks)
            }
        }
        isDraining = false
    }

    /// Vrai si l'utilisateur a laissé les notifications, faux tant qu'il n'a pas été interrogé ou s'il les a coupées.
    private static func authorization() async -> (isDetermined: Bool, isAllowed: Bool) {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        #if os(macOS)
            let allowed = status == .authorized || status == .provisional
        #else
            let allowed = status == .authorized || status == .provisional || status == .ephemeral
        #endif
        return (status != .notDetermined, allowed)
    }

    private static func schedule(_ task: TaskItem) async {
        let center = UNUserNotificationCenter.current()
        // La permission n'est demandée qu'au premier rappel choisi par l'utilisateur (décision D16). Tant qu'elle ne
        // l'a pas été, rien n'a pu être programmé : une tâche reçue d'iCloud ou installée par un modèle n'y touche pas.
        let (isDetermined, isAllowed) = await authorization()
        guard isDetermined else { return }

        // Le retrait se fait même si les notifications ont été coupées depuis : iOS garde les rappels déjà programmés,
        // et une tâche terminée ou supprimée entre-temps sonnerait le jour où elles sont réautorisées. Tous les rangs sont
        // retirés : un rappel supprimé ne doit pas rester programmé.
        center.removePendingNotificationRequests(withIdentifiers: ReminderPlan.identifiers(taskId: task.id))
        guard isAllowed else { return }
        for (index, date) in ReminderPlan.fireDates(for: task).enumerated() {
            await add(taskId: task.id, index: index, title: task.title, date: date, to: center)
        }
    }

    /// Remplace tous les rappels de tâches par les 64 plus proches (D128).
    private static func scheduleAll(_ tasks: [TaskItem]) async {
        let center = UNUserNotificationCenter.current()
        let (isDetermined, isAllowed) = await authorization()
        guard isDetermined else { return }

        // Seules les notifications de tâches sont retirées : elles portent toutes `taskId`.
        let stale = await center.pendingNotificationRequests().filter { $0.content.userInfo["taskId"] != nil }.map(\.identifier)
        center.removePendingNotificationRequests(withIdentifiers: stale)
        guard isAllowed else { return }
        for entry in ReminderPlan.entries(for: tasks) {
            await add(taskId: entry.taskId, index: entry.index, title: entry.title, date: entry.date, to: center)
        }
    }

    private static func add(taskId: UUID, index: Int, title: String, date: Date, to center: UNUserNotificationCenter) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.sound = .default
        content.userInfo = ["taskId": taskId.uuidString]
        // Avec son fuseau, le rappel sonne à l'instant prévu même si l'iPhone change de fuseau avant de relancer l'app (D147).
        var components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        components.timeZone = .current
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let identifier = ReminderPlan.identifier(taskId: taskId, index: index)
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
