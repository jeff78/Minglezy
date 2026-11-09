import EventKit
import Foundation

/// Un événement du Calendrier d'Apple, tel que l'agenda des tâches le montre (décision D128). Lecture seule : Minglezy n'écrit
/// jamais dans le Calendrier.
public struct CalendarEvent: Sendable, Identifiable, Equatable, Hashable {
    public let id: String
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    /// Le nom du calendrier (« Maison », « Travail »...).
    public let calendarTitle: String

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool = false, calendarTitle: String = "") {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendarTitle = calendarTitle
    }
}

/// Où en est l'accès au Calendrier.
public enum CalendarAccess: Sendable, Equatable {
    /// L'utilisateur n'a pas encore été interrogé : la fenêtre du système n'a jamais été montrée.
    case notDetermined
    case allowed
    /// Refusé, ou limité à l'écriture : l'agenda ne montre rien et ne redemande pas.
    case denied
}

/// Les événements du Calendrier d'Apple (décision D128). Voir les événements dans l'agenda est libre, sans abonnement.
public protocol CalendarEventsProviding: Sendable {
    func access() -> CalendarAccess

    /// Demande l'accès complet aux événements. Le système n'affiche sa fenêtre qu'à la première demande.
    /// Appelée seulement quand l'utilisateur touche « Afficher mes événements », jamais au lancement.
    func requestAccess() async -> Bool

    /// Les événements qui touchent `[start, end[`, dans l'ordre : ceux de la journée entière d'abord, puis par heure de début.
    func events(from start: Date, to end: Date) -> [CalendarEvent]
}

/// Sans Calendrier. Valeur par défaut des aperçus et des tests.
public struct NoCalendarEvents: CalendarEventsProviding {
    public init() {}
    public func access() -> CalendarAccess { .denied }
    public func requestAccess() async -> Bool { false }
    public func events(from start: Date, to end: Date) -> [CalendarEvent] { [] }
}

/// Un Calendrier fixé à la main, pour les tests et les parcours d'interface.
public final class ManualCalendarEvents: CalendarEventsProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var currentAccess: CalendarAccess
    private var all: [CalendarEvent]
    private let grantsAccess: Bool

    /// - Parameter grantsAccess: ce que répond l'utilisateur quand on lui demande l'accès.
    public init(access: CalendarAccess = .allowed, events: [CalendarEvent] = [], grantsAccess: Bool = true) {
        self.currentAccess = access
        self.all = events
        self.grantsAccess = grantsAccess
    }

    public func access() -> CalendarAccess { lock.withLock { currentAccess } }

    public func requestAccess() async -> Bool {
        lock.withLock {
            currentAccess = grantsAccess ? .allowed : .denied
            return grantsAccess
        }
    }

    public func events(from start: Date, to end: Date) -> [CalendarEvent] {
        let current = lock.withLock { (access: currentAccess, events: all) }
        guard current.access == .allowed else { return [] }
        return current.events.filter { $0.start < end && $0.end > start }.sorted(by: CalendarEvent.isOrderedBefore)
    }
}

extension CalendarEvent {
    /// Les événements de la journée entière d'abord, puis par heure de début.
    static func isOrderedBefore(_ lhs: CalendarEvent, _ rhs: CalendarEvent) -> Bool {
        if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
        return lhs.start < rhs.start
    }
}

/// Le Calendrier d'Apple, par EventKit. L'accès est demandé en lecture complète, jamais en écriture.
public final class SystemCalendarEvents: CalendarEventsProviding, @unchecked Sendable {
    private let store = EKEventStore()

    public init() {}

    public func access() -> CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notDetermined
        case .fullAccess: .allowed
        default: .denied
        }
    }

    public func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    public func events(from start: Date, to end: Date) -> [CalendarEvent] {
        guard access() == .allowed else { return [] }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        return store.events(matching: predicate)
            .map { event in
                CalendarEvent(
                    id: event.eventIdentifier ?? UUID().uuidString + (event.startDate?.description ?? ""),
                    title: event.title ?? "",
                    start: event.startDate ?? start,
                    end: event.endDate ?? end,
                    isAllDay: event.isAllDay,
                    calendarTitle: event.calendar?.title ?? ""
                )
            }
            .sorted(by: CalendarEvent.isOrderedBefore)
    }
}
