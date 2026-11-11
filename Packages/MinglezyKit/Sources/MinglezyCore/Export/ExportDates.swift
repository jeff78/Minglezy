import Foundation

/// Les dates de l'export, en heure locale de l'utilisateur et au format ISO 8601.
enum ExportDates {
    /// Le jour, sans heure : « 2030-05-14 ». Une échéance est le début d'un jour local, elle ne doit pas glisser d'un jour en UTC.
    /// Le calendrier grégorien dans le fuseau de l'utilisateur. L'ISO 8601 et le zip sont grégoriens, quel que soit le calendrier
    /// choisi dans les réglages de l'iPhone (bouddhiste en Thaïlande, japonais, hégirien…).
    static var gregorian: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    static func day(_ date: Date, calendar: Calendar = gregorian) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Le moment, avec son décalage horaire : « 2030-05-14T10:30:00+02:00 ».
    static func moment(_ date: Date, timeZone: TimeZone = .current) -> String {
        Date.ISO8601FormatStyle(timeZone: timeZone)
            .year().month().day()
            .time(includingFractionalSeconds: false)
            .timeZone(separator: .colon)
            .format(date)
    }
}
