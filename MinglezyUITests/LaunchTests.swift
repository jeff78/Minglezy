import XCTest

final class LaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testFourTabsAreVisibleAtLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        for label in ["Dossiers", "Notes", "Tâches", "Recherche"] {
            XCTAssertTrue(tabBar.buttons[label].exists, "Onglet manquant \(label)")
        }
    }

    @MainActor
    func testCreateNoteButtonIsVisibleOnMainTabs() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()

        // Le bouton plus crée une note, sauf dans l'onglet Tâches (une tâche) et dans Dossiers (un dossier).
        for (label, button) in [("Notes", "Nouvelle note"), ("Tâches", "Nouvelle tâche"), ("Dossiers", "Nouveau dossier")] {
            app.tabBars.buttons[label].tap()
            XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 3), "Bouton plus absent sur \(label)")
        }
    }

    /// Le bouton de création est dans la barre du haut, à droite, comme dans les apps d'Apple (D131) : plus de bouton flottant.
    @MainActor
    func testCreateButtonIsInTheTopRightCorner() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()

        for (label, button) in [("Notes", "Nouvelle note"), ("Tâches", "Nouvelle tâche"), ("Dossiers", "Nouveau dossier")] {
            app.tabBars.buttons[label].tap()
            let create = app.navigationBars.buttons[button]
            XCTAssertTrue(create.waitForExistence(timeout: 3), "Bouton de création absent de la barre sur \(label)")
            let screen = app.windows.firstMatch.frame
            XCTAssertGreaterThan(create.frame.midX, screen.width * 0.75, "Le bouton de création est à droite (\(label))")
            XCTAssertLessThan(create.frame.midY, screen.height * 0.2, "Le bouton de création est en haut (\(label))")
        }
    }
}

extension XCUIApplication {
    /// Quitte la note ouverte par le bouton de retour : une note neuve s'ouvre dans la pile comme les autres (D131).
    func leaveNote() {
        navigationBars.buttons.element(boundBy: 0).tap()
    }

    /// Ouvre les réglages, en dernier dans le menu « … » de l'onglet affiché (D132).
    func openSettings() {
        let menus = ["notes.options", "tasks.options", "spaces.options"].map { buttons[$0] }
        let menu = menus.first { $0.exists && $0.isHittable } ?? menus[0]
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "Le menu « … » est dans la barre")
        menu.tap()
        buttons["settings.open"].tap()
    }

    /// Ouvre le filtre des notes, dans le menu « … » de l'onglet Notes (D132).
    func openNoteFilter() {
        let menu = buttons["notes.options"]
        XCTAssertTrue(menu.waitForExistence(timeout: 20))
        menu.tap()
        buttons["notes.filter"].tap()
    }

    /// Montre les tâches en liste ou en calendrier, par le menu « … » de l'onglet Tâches (D132).
    func showTasks(asCalendar: Bool) {
        let menu = buttons["tasks.options"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "Le menu « … » est dans la barre")
        menu.tap()
        // Les captures de la fiche se font en anglais (D161) : le même bouton s'appelle « Calendar » ou « List ».
        let names = asCalendar ? ["Calendrier", "Calendar"] : ["Liste", "List"]
        buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch.tap()
    }

    /// Choisit une présentation des tâches (lignes, calendrier, contenu des jours) dans le menu « … » de l'onglet Tâches.
    func chooseTaskPresentation(_ option: String) {
        let menu = buttons["tasks.options"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        menu.tap()
        buttons["tasks.presentation"].tap()
        buttons[option].firstMatch.tap()
    }
}
