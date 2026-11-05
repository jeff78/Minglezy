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
        for label in ["Accueil", "Tâches", "Dossiers", "Recherche"] {
            XCTAssertTrue(tabBar.buttons[label].exists, "Onglet manquant \(label)")
        }
    }

    @MainActor
    func testCreateNoteButtonIsVisibleOnMainTabs() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()

        // Le bouton plus crée une note, sauf dans l'onglet Tâches (une tâche) et dans Dossiers (un dossier).
        for (label, button) in [("Accueil", "Nouvelle note"), ("Tâches", "Nouvelle tâche"), ("Dossiers", "Nouveau dossier")] {
            app.tabBars.buttons[label].tap()
            XCTAssertTrue(app.buttons[button].waitForExistence(timeout: 3), "Bouton plus absent sur \(label)")
        }
    }

    @MainActor
    func testCreateButtonStaysInTheBottomRightCorner() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()

        for label in ["Accueil", "Tâches", "Dossiers"] {
            app.tabBars.buttons[label].tap()
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Nouvel' OR label BEGINSWITH 'Nouveau'")).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 3))
            let screen = app.windows.firstMatch.frame
            XCTAssertGreaterThan(button.frame.midX, screen.width * 0.75, "Le bouton plus est à droite, à portée du pouce (\(label))")
            XCTAssertGreaterThan(button.frame.midY, screen.height * 0.75, "Le bouton plus est en bas (\(label))")
        }
    }
}
