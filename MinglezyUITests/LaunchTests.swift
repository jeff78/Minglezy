import XCTest

final class LaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testFourTabsAreVisibleAtLaunch() {
        let app = XCUIApplication()
        app.launch()

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 5))
        for label in ["Accueil", "Tâches", "Espaces", "Recherche"] {
            XCTAssertTrue(tabBar.buttons[label].exists, "Onglet manquant \(label)")
        }
    }
}
