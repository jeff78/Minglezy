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

    @MainActor
    func testChangePasswordFromSettings() {
        let app = launch()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        type("Coffre", into: app.textFields["note.title"])
        type("Code 4821", into: body)
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lock"].tap()
        type("premiermot1", into: app.secureTextFields["lock.password"])
        type("premiermot1", into: app.secureTextFields["lock.confirmation"])
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lockNow"].tap()
        if app.buttons["Annuler"].waitForExistence(timeout: 3) { app.buttons["Annuler"].tap() }
        app.buttons["Terminé"].tap()

        // Dans les réglages, le mot de passe se change : l'actuel est demandé.
        app.buttons["settings.open"].firstMatch.tap()
        XCTAssertTrue(app.buttons["settings.lock.change"].waitForExistence(timeout: 5))
        app.buttons["settings.lock.change"].tap()
        type("mauvaismot1", into: app.secureTextFields["lock.password"])
        type("secondmot12", into: app.secureTextFields["lock.newPassword"])
        type("secondmot12", into: app.secureTextFields["lock.confirmation"])
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(app.staticTexts["Ce mot de passe est incorrect."].waitForExistence(timeout: 5))
        type("premiermot1", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(app.buttons["settings.done"].waitForExistence(timeout: 5))
        app.buttons["settings.done"].tap()
        XCTAssertTrue(app.buttons["settings.done"].waitForNonExistence(timeout: 5))

        // L'ancien mot de passe est refusé, le nouveau ouvre la note.
        app.staticTexts["Coffre"].firstMatch.tap()
        type("premiermot1", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(app.staticTexts["Ce mot de passe est incorrect."].waitForExistence(timeout: 5))
        type("secondmot12", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        XCTAssertEqual(app.textViews["note.body"].value as? String, "Code 4821")
    }
}
