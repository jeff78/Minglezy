import Foundation
import Testing

@testable import MinglezyFeatures

/// Les choix de départ de l'affichage (D108) : le mois, les titres dans les cases, les lignes compactes, les notes en galerie.
@Suite("Réglages d'affichage de départ")
struct DisplayDefaultsTests {
    private func freshDefaults() throws -> UserDefaults {
        let name = "test.display.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test("Les choix de départ sont le calendrier en mois, les titres, le compact et la galerie")
    func standardChoices() {
        #expect(CalendarStyle.standard == .month)
        #expect(CalendarTaskDisplay.standard == .titles)
        #expect(TaskRowDensity.standard == .compact)
        #expect(NoteListPreferences.standardLayout == .gallery)
        #expect(TasksViewMode.standardShowsCalendar)
    }

    @Test("Sans rien d'enregistré, les notes s'affichent en galerie")
    func notesStartAsGallery() {
        let saved = UserDefaults.standard.string(forKey: NoteListPreferences.layoutKey)
        defer { UserDefaults.standard.set(saved, forKey: NoteListPreferences.layoutKey) }
        UserDefaults.standard.removeObject(forKey: NoteListPreferences.layoutKey)
        #expect(NoteListPreferences.layout == .gallery)
    }

    @Test("Les tests d'interface repartent de l'ancien affichage, ou des vrais choix avec les réglages d'usine")
    func resetForTests() throws {
        let defaults = try freshDefaults()
        DisplayDefaults.resetForTests(factory: false, defaults: defaults)
        #expect(defaults.string(forKey: CalendarStyle.key) == "weekThenMonth")
        #expect(defaults.string(forKey: CalendarTaskDisplay.key) == "dots")
        #expect(defaults.string(forKey: TaskRowDensity.key) == "comfortable")
        #expect(defaults.string(forKey: NoteListPreferences.layoutKey) == "list")
        #expect(defaults.object(forKey: TasksViewMode.key) as? Bool == false)

        DisplayDefaults.resetForTests(factory: true, defaults: defaults)
        #expect(defaults.object(forKey: CalendarStyle.key) == nil)
        #expect(defaults.object(forKey: CalendarTaskDisplay.key) == nil)
        #expect(defaults.object(forKey: TaskRowDensity.key) == nil)
        #expect(defaults.object(forKey: NoteListPreferences.layoutKey) == nil)
        #expect(defaults.object(forKey: TasksViewMode.key) == nil)
    }
}
