import XCTest

@MainActor
final class SettingsTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    fileprivate func launch(reset: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = reset ? ["-reset-data"] : []
        app.launch()
        return app
    }

    fileprivate func openSettings(in app: XCUIApplication) {
        let button = app.buttons["settings.open"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Le bouton des réglages est dans l'onglet Notes")
        button.tap()
        XCTAssertTrue(app.navigationBars["Réglages"].waitForExistence(timeout: 5))
    }

    /// Les réglages sont une liste : une ligne hors de l'écran n'existe pas encore. On fait défiler jusqu'à elle.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        var swipes = 0
        while !element.exists, swipes < 5 {
            app.collectionViews.firstMatch.swipeUp()
            swipes += 1
        }
    }

    private func syncStatus(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["settings.sync.status"]
    }

    func testSettingsOpenFromNotesAndClose() {
        let app = launch(reset: true)
        openSettings(in: app)

        reveal(syncStatus(in: app), in: app)
        XCTAssertTrue(app.staticTexts["iCloud"].exists || app.otherElements["iCloud"].exists || app.switches["settings.sync.toggle"].exists)
        XCTAssertTrue(syncStatus(in: app).waitForExistence(timeout: 5))
        // Les tests d'interface n'utilisent pas iCloud.
        XCTAssertTrue(app.staticTexts["La synchronisation n'est pas disponible dans cette version."].exists)

        app.buttons["settings.done"].tap()
        XCTAssertTrue(app.buttons["settings.open"].waitForExistence(timeout: 5))
    }

    /// Sans compte iCloud (cas du simulateur), l'app reste entièrement utilisable et l'explique dans les réglages.
    func testAppWorksWithTheRealSyncServiceAndNoICloudAccount() {
        var app = launch(reset: true)
        app.terminate()
        app = launch(reset: false)

        // Écrire une note fonctionne sans attendre iCloud.
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("Écrite sans réseau")
        app.buttons["Terminé"].tap()
        XCTAssertTrue(app.staticTexts["Écrite sans réseau"].waitForExistence(timeout: 5))

        openSettings(in: app)
        let toggle = app.switches["settings.sync.toggle"]
        reveal(toggle, in: app)
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        reveal(syncStatus(in: app), in: app)
        XCTAssertTrue(syncStatus(in: app).waitForExistence(timeout: 5))

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "reglages-icloud"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testDeleteICloudDataAsksForConfirmation() {
        let app = launch(reset: false)
        openSettings(in: app)
        // Avec le vrai service, le bouton est actif : il demande confirmation avant d'effacer quoi que ce soit.
        let delete = app.buttons["settings.sync.delete"]
        reveal(delete, in: app)
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirm = app.buttons["Supprimer de iCloud"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Rien n'est effacé avant la confirmation")
        // Sous iOS 26 la confirmation s'ancre au bouton : un toucher à côté l'annule.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.12)).tap()
        XCTAssertFalse(confirm.waitForExistence(timeout: 2))
        XCTAssertTrue(app.navigationBars["Réglages"].exists)
    }
}

extension SettingsTests {
    /// Le bouton d'export ouvre la feuille de partage avec l'archive, qui se construit à ce moment-là.
    func testExportOpensTheShareSheet() {
        let app = launch(reset: true)
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("À exporter")
        app.buttons["Terminé"].tap()

        openSettings(in: app)
        let export = app.buttons["settings.export"]
        XCTAssertTrue(export.waitForExistence(timeout: 5), "L'export est toujours disponible dans les réglages")
        export.tap()

        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 15), "La feuille de partage iOS s'ouvre")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "export-partage"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
