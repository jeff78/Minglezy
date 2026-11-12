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
        app.openSettings()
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
        XCTAssertTrue(app.buttons["notes.options"].waitForExistence(timeout: 5))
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
        app.leaveNote()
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

    /// L'aide et le contact sont dans l'app (D157) : la ligne des réglages l'ouvre, et les questions se déplient.
    func testSupportOpensInsideTheAppAndQuestionsUnfold() {
        let app = launch(reset: true)
        openSettings(in: app)

        let link = app.buttons["settings.support"]
        reveal(link, in: app)
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()

        XCTAssertTrue(app.navigationBars["Aide et contact de Minglezy"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["support.write"].exists)
        XCTAssertTrue(app.staticTexts["Pour t'aider plus vite"].exists)

        // Une réponse n'est pas visible tant que sa question est fermée.
        let answer = app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Apple qui gère'")).firstMatch
        XCTAssertFalse(answer.exists)
        let question = app.buttons["Comment gérer ou arrêter mon abonnement ?"]
        XCTAssertTrue(question.waitForExistence(timeout: 5))
        question.tap()
        XCTAssertTrue(answer.waitForExistence(timeout: 5))

        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "aide-et-contact"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Les conditions d'utilisation (règle 3.1.2) sont dans les réglages, à côté de la confidentialité, pour tout le monde.
    /// On ne touche pas la ligne : elle ouvre Safari.
    func testTermsOfUseAreInSettingsNextToPrivacy() {
        let app = launch(reset: true)
        openSettings(in: app)

        let privacy = app.buttons["settings.privacy"]
        let terms = app.links["settings.terms"]
        reveal(terms, in: app)
        XCTAssertTrue(privacy.waitForExistence(timeout: 5))
        XCTAssertTrue(terms.waitForExistence(timeout: 5), "Les conditions d'utilisation ont leur ligne dans les réglages")
        XCTAssertEqual(terms.label, "Conditions d'utilisation")
        XCTAssertGreaterThan(terms.frame.minY, privacy.frame.minY, "La ligne vient juste après la confidentialité")
    }

    func testDeleteICloudDataAsksForConfirmation() {
        let app = launch(reset: false)
        openSettings(in: app)
        // Avec le vrai service, le bouton est actif : il demande confirmation avant d'effacer quoi que ce soit.
        let delete = app.buttons["settings.sync.delete"]
        reveal(delete, in: app)
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        let confirm = app.buttons["Supprimer d'iCloud"]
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
        app.leaveNote()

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
