import XCTest

/// Verrouiller une note (décisions D94 à D96). Le menu « Verrouiller » n'existe que dans la configuration Debug.
final class LockTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()
        return app
    }

    @MainActor
    private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    @MainActor
    func testLockAndReopenANote() {
        let app = launch()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        type("Coffre", into: app.textFields["note.title"])
        type("Code 4821", into: body)

        // Premier verrouillage : le mot de passe est créé.
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lock"].tap()
        type("motdepasse1", into: app.secureTextFields["lock.password"])
        type("motdepasse1", into: app.secureTextFields["lock.confirmation"])
        app.buttons["lock.submit"].tap()

        // La note reste ouverte et lisible, puis « Verrouiller maintenant » la referme.
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lockNow"].tap()
        XCTAssertTrue(app.staticTexts["Cette note est verrouillée."].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Code 4821"].exists)
        XCTAssertFalse(app.textViews["note.body"].exists)

        // Dans la liste : le titre, sans le contenu.
        if app.buttons["Annuler"].waitForExistence(timeout: 3) { app.buttons["Annuler"].tap() }
        app.buttons["Terminé"].tap()
        XCTAssertTrue(app.staticTexts["Coffre"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Code 4821"].exists)

        // Rouvrir : un mauvais mot de passe est refusé, le bon ouvre la note.
        app.staticTexts["Coffre"].firstMatch.tap()
        type("mauvaismot1", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(app.staticTexts["Ce mot de passe est incorrect."].waitForExistence(timeout: 5))
        type("motdepasse1", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        let reopened = app.textViews["note.body"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 5))
        XCTAssertEqual(reopened.value as? String, "Code 4821")
    }
}
