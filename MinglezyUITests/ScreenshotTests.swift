import XCTest

/// Produit les captures d'écran de la fiche App Store à partir des données d'exemple (`-demo-data`).
///
/// ```
/// TEST_RUNNER_SHOTS_DIR=docs/appstore/screenshots xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
///   -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' -only-testing:MinglezyUITests/ScreenshotTests
/// ```
/// App Store Connect demande le 6,9 pouces (iPhone Pro Max). Les captures sont aussi jointes au résultat de test.
@MainActor
final class ScreenshotTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let directory = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try? screenshot.pngRepresentation.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).png"))
        }
    }

    func testAppStoreScreenshots() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-data"]
        app.launch()

        // Accueil : tâches du jour, favoris, notes récentes.
        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 10))
        snapshot("1-accueil", app)

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.staticTexts["En retard"].waitForExistence(timeout: 5))
        snapshot("2-taches", app)

        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.staticTexts["Voyage à Lisbonne"].waitForExistence(timeout: 5))
        snapshot("3-espaces", app)

        app.staticTexts["Voyage à Lisbonne"].tap()
        XCTAssertTrue(app.staticTexts["Itinéraire Lisbonne"].firstMatch.waitForExistence(timeout: 5))
        snapshot("4-dossier", app)

        app.tabBars.buttons["Accueil"].tap()
        app.staticTexts["Idées pour le week-end"].firstMatch.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5))
        snapshot("5-note", app)
        app.navigationBars.buttons.firstMatch.tap()

        app.tabBars.buttons["Recherche"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("lisbonne")
        XCTAssertTrue(app.staticTexts["Itinéraire Lisbonne"].firstMatch.waitForExistence(timeout: 5))
        snapshot("6-recherche", app)
    }
}
