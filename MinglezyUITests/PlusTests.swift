import XCTest

/// Minglezy Plus : l'écran d'abonnement n'apparaît que sur demande, et les fonctions Plus s'ouvrent avec l'abonnement.
/// `-fake-plus` et `-fake-plus-off` fixent l'état de l'abonnement.
@MainActor
final class PlusTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"] + arguments
        app.launch()
        return app
    }

    private func shot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testNoPaywallBeforeTheFirstNote() {
        let app = launch([])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["plus.sheet"].exists, "Aucun écran payant avant la première note")
    }

    func testSubscriptionScreenOffersRestoreAndCloses() {
        let app = launch(["-fake-plus-off"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5))
        app.buttons["settings.plus.discover"].tap()

        let sheet = app.otherElements["plus.sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 8), "L'écran d'abonnement s'ouvre")
        XCTAssertTrue(app.staticTexts["Minglezy Plus"].waitForExistence(timeout: 5))
        // Le bouton de restauration exigé par l'App Store vient de StoreKit, dans la langue du système.
        let restore = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'restaur' OR label CONTAINS[c] 'restore' OR label CONTAINS[c] 'rétabl'")
        ).firstMatch
        let found = restore.waitForExistence(timeout: 15)
        shot("abonnement", app)
        XCTAssertTrue(found, "Le bouton pour restaurer les achats est sur l'écran d'abonnement")

        // StoreKit fournit lui-même le bouton de fermeture de la feuille d'abonnement.
        let close = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'ferm' OR label CONTAINS[c] 'close' OR label CONTAINS[c] 'dismiss'")
        ).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5), "On revient aux réglages")
    }

    func testSettingsOffersPlusAndRestore() {
        let app = launch(["-fake-plus-off"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.plus.restore"].exists, "Exigence de l'App Store : restaurer les achats")
        app.buttons["settings.plus.discover"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8))
    }

    func testPrivacyPolicyOpensInsideTheApp() {
        let app = launch(["-fake-plus-off"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5))
        app.buttons["settings.plus.discover"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8))

        // Le lien de StoreKit, dans la langue du système, ouvre la politique de l'app et non une page web.
        let link = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'confidentialité' OR label CONTAINS[c] 'privacy'")
        ).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 15), "Le lien vers la politique de confidentialité est sur l'écran d'abonnement")
        link.tap()
        XCTAssertTrue(app.staticTexts["Dans iCloud"].waitForExistence(timeout: 8), "La politique s'affiche dans l'app")
        shot("confidentialite", app)

        // La flèche de retour du système ramène à l'écran d'abonnement. Les réglages, dessous, ont leur propre barre.
        app.navigationBars["Confidentialité"].buttons.firstMatch.tap()
        XCTAssertTrue(link.waitForExistence(timeout: 5), "On revient à l'écran d'abonnement")
        XCTAssertFalse(app.staticTexts["Dans iCloud"].exists)
    }

    func testSettingsShowsPlusIsActive() {
        let app = launch(["-fake-plus"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["settings.plus.active"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings.plus.discover"].exists)
    }
}
