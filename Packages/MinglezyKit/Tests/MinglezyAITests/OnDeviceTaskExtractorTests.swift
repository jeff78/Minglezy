import Foundation
import Testing

@testable import MinglezyAI
@testable import MinglezyCore

private var paris: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
    return calendar
}

@Suite("Extraction de tâches, partie sans modèle")
struct TaskExtractionHelpersTests {
    @Test("Une date AAAA-MM-JJ est lue, une date impossible ou mal écrite est refusée")
    func dates() {
        let parsed = OnDeviceTaskExtractor.date(from: "2030-05-14", calendar: paris)
        let parts = parsed.map { paris.dateComponents([.year, .month, .day], from: $0) }
        #expect(parts?.year == 2030 && parts?.month == 5 && parts?.day == 14)
        #expect(OnDeviceTaskExtractor.date(from: " 2030-05-14 ", calendar: paris) != nil)
        #expect(OnDeviceTaskExtractor.date(from: "2030-02-31", calendar: paris) == nil)
        #expect(OnDeviceTaskExtractor.date(from: "demain", calendar: paris) == nil)
        #expect(OnDeviceTaskExtractor.date(from: "14/05/2030", calendar: paris) == nil)
        #expect(OnDeviceTaskExtractor.date(from: "", calendar: paris) == nil)
    }

    @Test("La réponse est nettoyée : titres vides et doublons retirés, dates invalides ignorées")
    func cleaning() {
        let tasks = OnDeviceTaskExtractor.tasks(
            from: [
                ("  Appeler le dentiste ", "2030-05-14"),
                ("", nil),
                ("appeler le dentiste", nil),
                ("Envoyer le devis", "n'importe quoi"),
                ("Réserver le train", nil),
            ],
            calendar: paris
        )
        #expect(tasks.map(\.title) == ["Appeler le dentiste", "Envoyer le devis", "Réserver le train"])
        #expect(tasks[0].dueDate != nil)
        #expect(tasks[1].dueDate == nil)
    }

    @Test("Le texte envoyé au modèle est tronqué pour les notes très longues")
    func promptIsBounded() {
        var note = Note(title: "Long")
        note.plainText = String(repeating: "mot ", count: 10_000)
        let prompt = OnDeviceTaskExtractor.prompt(for: note)
        #expect(prompt.count < OnDeviceTaskExtractor.maximumCharacters + 100)
        #expect(prompt.hasPrefix("Titre de la note : Long"))
    }

    @Test("Les instructions donnent la date du jour pour lire « demain »")
    func instructionsCarryToday() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        #expect(OnDeviceTaskExtractor.instructions(now: now).contains("Aujourd'hui, nous sommes le 2026-09"))
    }

    @Test("Sans IA disponible, l'extraction échoue proprement au lieu de planter")
    func unavailableFailsCleanly() async {
        let extractor = OnDeviceTaskExtractor()
        guard extractor.availability != .available else { return }
        await #expect(throws: TaskExtractionError.failed) {
            _ = try await extractor.extractTasks(from: Note(title: "x"), now: .now)
        }
    }
}

@Suite("Extraction de tâches, avec le vrai modèle")
struct OnDeviceModelTests {
    /// Ne s'exécute que sur une machine où Apple Intelligence est disponible (le simulateur utilise le modèle du Mac).
    @Test("Une note avec des actions claires donne des tâches")
    func realModel() async throws {
        let extractor = OnDeviceTaskExtractor()
        guard extractor.availability == .available else {
            print("MESURE IA indisponible : \(extractor.availability)")
            return
        }
        var note = Note(title: "Réunion de projet")
        note.setBlocks([
            NoteBlock(text: "Compte rendu de la réunion d'équipe."),
            NoteBlock(kind: .bullet, text: "Marie doit envoyer le devis au client avant vendredi."),
            NoteBlock(kind: .bullet, text: "Je dois réserver la salle pour la prochaine réunion."),
            NoteBlock(text: "Le budget est de 12 000 euros."),
        ])
        let clock = ContinuousClock()
        var tasks: [ExtractedTask] = []
        let time = try await clock.measure {
            tasks = try await extractor.extractTasks(from: note, now: .now)
        }
        print("MESURE IA \(tasks.count) tâches en \(time) : \(tasks.map(\.title))")
        #expect(!tasks.isEmpty)
    }
}
