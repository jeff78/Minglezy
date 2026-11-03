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
        for label in ["Accueil", "Tâches", "Espaces", "Recherche"] {
            XCTAssertTrue(tabBar.buttons[label].exists, "Onglet manquant \(label)")
        }
    }

    @MainActor
    func testCreateNoteButtonIsVisibleOnMainTabs() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()

        for label in ["Accueil", "Tâches", "Espaces"] {
            app.tabBars.buttons[label].tap()
            XCTAssertTrue(app.buttons["Nouvelle note"].waitForExistence(timeout: 3), "Bouton plus absent sur \(label)")
        }
    }
}
