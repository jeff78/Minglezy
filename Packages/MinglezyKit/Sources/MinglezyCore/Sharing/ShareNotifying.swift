import Foundation
import Synchronization
import UserNotifications

/// Prévient l'utilisateur de ce que d'autres ont fait dans ce qui est partagé (décision D113, jalon 4).
///
/// Minglezy n'a pas de serveur : c'est l'iPhone de la personne qui affiche la notification, quand CloudKit le réveille pour lui remettre
/// un changement. iOS ne garantit pas ce réveil (économie d'énergie, app fermée de force) : la notification peut arriver en retard.
public protocol ShareNotifying: Sendable {
    func notify(_ activities: [ShareActivity]) async
}

public struct NoShareNotifier: ShareNotifying {
    public init() {}
    public func notify(_ activities: [ShareActivity]) async {}
}

/// Les notes ouvertes à l'écran : on ne prévient pas de ce qu'on est en train de lire.
public final class OpenItems: Sendable {
    public static let shared = OpenItems()
    private let ids = Mutex<Set<UUID>>([])
    public init() {}
    public func open(_ id: UUID) { ids.withLock { _ = $0.insert(id) } }
    public func close(_ id: UUID) { ids.withLock { _ = $0.remove(id) } }
    public func contains(_ id: UUID) -> Bool { ids.withLock { $0.contains(id) } }
}

/// Notification locale réelle. Elle ne demande jamais l'autorisation (décision D16, elle se demande au premier rappel, au premier
/// partage ou à la première invitation acceptée) et ne fait rien si elle n'est pas accordée.
public final class SystemShareNotifier: ShareNotifying {
    private let activity: ShareActivityRepository
    private let open: OpenItems
    private let queue = NotifyQueue()

    public init(activity: ShareActivityRepository, open: OpenItems) {
        self.activity = activity
        self.open = open
    }

    public func notify(_ activities: [ShareActivity]) async {
        var toSend: [ShareActivity] = []
        for item in activities {
            guard !open.contains(item.itemId), (try? await activity.shouldNotify(item)) == true else { continue }
            toSend.append(item)
        }
        guard !toSend.isEmpty else { return }
        // Jamais sur le chemin d'une synchronisation (D39) : la file répond tout de suite.
        await queue.enqueue(toSend)
    }
}

private actor NotifyQueue {
    private var pending: [ShareActivity] = []
    private var isDraining = false

    func enqueue(_ items: [ShareActivity]) {
        pending += items
        guard !isDraining else { return }
        isDraining = true
        Task { await drain() }
    }

    private func drain() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let allowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
        while !pending.isEmpty {
            let item = pending.removeFirst()
            guard allowed else { continue }
            let content = UNMutableNotificationContent()
            content.title = item.sentence
            content.sound = .default
            // Un seul message par élément : le suivant remplace le précédent, pour ne pas inonder l'écran verrouillé.
            let request = UNNotificationRequest(identifier: "share-\(item.itemId.uuidString)", content: content, trigger: nil)
            try? await center.add(request)
        }
        isDraining = false
    }
}
