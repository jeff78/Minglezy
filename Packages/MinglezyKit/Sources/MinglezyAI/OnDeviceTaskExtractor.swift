import Foundation
import FoundationModels
import MinglezyCore

/// Une tâche telle que le modèle la décrit. La structure guide sa réponse : titre court, date au format fixe.
@Generable(description: "Une tâche concrète à faire, repérée dans une note")
private struct GeneratedTask {
    @Guide(description: "Le titre de la tâche, court, à l'impératif, sans la date ni les détails. Par exemple « Appeler le dentiste ».")
    var title: String

    @Guide(description: "La date limite au format AAAA-MM-JJ si la note en donne une pour cette tâche. Vide sinon.")
    var dueDate: String?
}

@Generable(description: "Les tâches à faire d'une note")
private struct GeneratedTasks {
    @Guide(
        description: "Les tâches concrètes de la note, dans l'ordre. Une liste vide si la note ne contient rien à faire.",
        .maximumCount(15)
    )
    var tasks: [GeneratedTask]
}

/// Repère les tâches d'une note avec l'IA d'Apple, sur l'iPhone : le texte de la note ne quitte jamais l'appareil
/// et rien ne passe par le réseau (décision D5).
public struct OnDeviceTaskExtractor: TaskExtracting {
    /// Le modèle a une fenêtre de contexte limitée : on ne lui donne que le début des notes très longues.
    static let maximumCharacters = 6_000

    public init() {}

    public var availability: TaskExtractionAvailability {
        switch SystemLanguageModel.default.availability {
        case .available: .available
        case .unavailable(.deviceNotEligible): .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): .notEnabled
        case .unavailable(.modelNotReady): .notReady
        case .unavailable: .deviceNotEligible
        }
    }

    public func extractTasks(from note: Note, now: Date) async throws -> [ExtractedTask] {
        guard availability == .available else { throw TaskExtractionError.failed }

        let session = LanguageModelSession(instructions: Self.instructions(now: now))
        do {
            let response = try await session.respond(to: Self.prompt(for: note), generating: GeneratedTasks.self)
            return Self.tasks(from: response.content.tasks.map { ($0.title, $0.dueDate) }, calendar: .current)
        } catch {
            throw TaskExtractionError.failed
        }
    }

    // MARK: - Texte envoyé au modèle

    static func instructions(now: Date) -> String {
        let today = now.formatted(.iso8601.year().month().day())
        return """
            Tu aides à repérer les tâches à faire dans une note écrite en français. \
            Ne retiens que les actions concrètes que l'auteur doit accomplir. \
            N'invente rien et ne reprends pas les simples informations. \
            Aujourd'hui, nous sommes le \(today). Si la note donne une date relative comme « demain » ou « lundi prochain », \
            calcule la date exacte à partir d'aujourd'hui.
            """
    }

    static func prompt(for note: Note) -> String {
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = String(note.plainText.prefix(maximumCharacters))
        return (title.isEmpty ? "" : "Titre de la note : \(title)\n") + "Texte de la note :\n\(text)"
    }

    // MARK: - Réponse du modèle

    /// Nettoie la réponse : titres vides ou doublons retirés, dates lues au format AAAA-MM-JJ, ignorées sinon.
    static func tasks(from generated: [(title: String, dueDate: String?)], calendar: Calendar) -> [ExtractedTask] {
        var seen: Set<String> = []
        var result: [ExtractedTask] = []
        for item in generated {
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty, seen.insert(title.lowercased()).inserted else { continue }
            result.append(ExtractedTask(title: title, dueDate: item.dueDate.flatMap { date(from: $0, calendar: calendar) }))
        }
        return result
    }

    /// « 2030-05-14 » donne ce jour, sinon `nil`. Une date qui n'existe pas (« 2030-02-31 ») est refusée.
    static func date(from text: String, calendar: Calendar) -> Date? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        let components = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        guard let date = calendar.date(from: components),
            calendar.dateComponents([.year, .month, .day], from: date) == components
        else { return nil }
        return date
    }
}
