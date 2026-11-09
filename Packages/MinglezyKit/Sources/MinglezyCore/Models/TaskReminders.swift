import Foundation

/// Les rappels multiples et les blocs de temps d'une tâche (décision D128).
extension TaskItem {
    /// Le plus de rappels qu'une tâche peut avoir, avec Minglezy Plus. Il protège aussi la limite des 64 notifications locales
    /// d'iOS (D16) : cinq rappels sur chaque tâche l'atteindraient vite.
    public static let maximumReminders = 5
    /// Le nombre de rappels sans abonnement. C'est ce que l'app offrait avant D128 : le gratuit n'a pas changé.
    public static let freeReminders = 1

    /// Tous les rappels : le premier (`reminderAt`), puis les autres, dans l'ordre où l'utilisateur les a posés.
    public var reminders: [Date] {
        (reminderAt.map { [$0] } ?? []) + extraReminders
    }

    /// Vrai si l'on peut encore en ajouter un, quel que soit l'abonnement.
    public var canAddReminder: Bool {
        reminders.count < Self.maximumReminders
    }

    // MARK: - Bloc de temps

    /// La durée proposée quand on donne une heure à une tâche.
    public static let defaultDurationMinutes = 60
    /// L'heure proposée quand on donne une heure à une tâche : 9 h.
    public static let defaultStartMinute = 9 * 60
    /// Les durées proposées dans l'écran de la tâche, en minutes.
    public static let durationChoices = [15, 30, 45, 60, 90, 120, 180, 240]

    /// Vrai si la tâche a une heure de début **et** une échéance : sans jour, l'heure ne dit rien.
    public var hasTimeBlock: Bool {
        dueAt != nil && startMinute != nil
    }

    /// Le début du bloc de temps : le jour de l'échéance, à l'heure choisie. `nil` sans échéance ou sans heure.
    public func startDate(calendar: Calendar = .current) -> Date? {
        guard let dueAt, let startMinute else { return nil }
        return calendar.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: dueAt)
    }

    /// La fin du bloc de temps. `nil` sans durée.
    public func endDate(calendar: Calendar = .current) -> Date? {
        guard let start = startDate(calendar: calendar), let durationMinutes else { return nil }
        return start.addingTimeInterval(TimeInterval(durationMinutes) * 60)
    }
}

/// Un rappel posé par rapport à l'heure de début d'une tâche : « 10 minutes avant » (D128). Il devient une date ordinaire une fois
/// posé. Si l'heure de la tâche change ensuite, le rappel ne la suit pas : c'est une date, comme les autres.
public enum ReminderOffset: Int, CaseIterable, Sendable, Identifiable {
    case atStart = 0
    case tenMinutes = 600
    case oneHour = 3_600
    case oneDay = 86_400

    public var id: Int { rawValue }

    /// La date du rappel pour une tâche qui commence à `start`.
    public func date(before start: Date) -> Date {
        start.addingTimeInterval(-TimeInterval(rawValue))
    }
}

extension [Date] {
    /// Le texte enregistré dans la synchronisation pour les rappels en plus : une liste JSON de millisecondes, `nil` pour une liste vide.
    /// Les dates sont en millisecondes comme partout ailleurs (D8), pour que deux listes identiques soient toujours égales.
    public var syncText: String? {
        guard !isEmpty else { return nil }
        let milliseconds = map(\.databaseMilliseconds)
        return (try? JSONEncoder().encode(milliseconds)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Lit le texte de la synchronisation. Un texte illisible, par exemple venu d'une version plus récente, donne une liste vide.
    public init(syncText: String?) {
        guard let data = syncText?.data(using: .utf8), let values = try? JSONDecoder().decode([Int64].self, from: data) else {
            self = []
            return
        }
        self = values.map { Date(timeIntervalSince1970: Double($0) / 1000) }
    }
}
