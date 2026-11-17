import XCTest

/// Verrouiller une note (décisions D94 à D96). Le menu « Verrouiller » n'existe que dans la configuration Debug.
final class LockTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        // Verrouiller une nouvelle note est une fonction Plus (D127) : ces parcours testent le verrou, pas l'abonnement.
        app.launchArguments = ["-reset-data", "-fake-plus"] + extra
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
        XCTAssertTrue(body.waitForExistence(timeout: 15))
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lockNow"].tap()
        XCTAssertTrue(app.staticTexts["Cette note est verrouillée."].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Code 4821"].exists)
        XCTAssertFalse(app.textViews["note.body"].exists)

        // Dans la liste : le titre, sans le contenu.
        XCTAssertFalse(app.secureTextFields["lock.password"].exists)
        app.leaveNote()
        XCTAssertTrue(app.staticTexts["Coffre"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Code 4821"].exists)

        // Rouvrir : un mauvais mot de passe est refusé, le bon ouvre la note.
        app.staticTexts["Coffre"].firstMatch.tap()
        type("mauvaismot1", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(app.staticTexts["Ce mot de passe est incorrect."].waitForExistence(timeout: 15))
        type("motdepasse1", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        let reopened = app.textViews["note.body"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 15))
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
        XCTAssertTrue(app.staticTexts["Cette note est verrouillée."].waitForExistence(timeout: 5))
        app.leaveNote()

        // Dans les réglages, le mot de passe se change : l'actuel est demandé.
        app.openSettings()
        XCTAssertTrue(app.buttons["settings.lock.change"].waitForExistence(timeout: 5))
        app.buttons["settings.lock.change"].tap()
        // Le même mot de passe est refusé.
        type("premiermot1", into: app.secureTextFields["lock.password"])
        type("premiermot1", into: app.secureTextFields["lock.newPassword"])
        type("premiermot1", into: app.secureTextFields["lock.confirmation"])
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(app.staticTexts["Choisis un mot de passe différent de l'actuel."].waitForExistence(timeout: 5))
        app.buttons["Annuler"].tap()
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

    /// Face ID est simulé (`-fake-biometrics`) : le simulateur n'a pas de visage enregistré.
    @MainActor
    func testFaceIDOpensANoteWithoutThePassword() {
        let app = launch(["-fake-biometrics"])
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        type("Coffre", into: app.textFields["note.title"])
        type("Code 4821", into: body)
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lock"].tap()
        type("motdepasse1", into: app.secureTextFields["lock.password"])
        type("motdepasse1", into: app.secureTextFields["lock.confirmation"])
        app.buttons["lock.submit"].tap()

        // Le premier mot de passe créé, Face ID est proposé.
        let use = app.alerts.buttons["Utiliser Face ID"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 8))
        use.tap()

        XCTAssertTrue(body.waitForExistence(timeout: 15))
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lockNow"].tap()
        // La note reste fermée, sans rien demander, jusqu'à ce qu'on touche « Déverrouiller ».
        XCTAssertTrue(app.staticTexts["Cette note est verrouillée."].waitForExistence(timeout: 15))
        XCTAssertFalse(app.textViews["note.body"].exists)
        XCTAssertFalse(app.secureTextFields["lock.password"].exists)
        // Face ID ouvre alors la note, sans mot de passe.
        app.buttons["lock.unlock"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.secureTextFields["lock.password"].exists)
        XCTAssertEqual(app.textViews["note.body"].value as? String, "Code 4821")
        app.leaveNote()

        // Éteint dans les réglages, le mot de passe est de nouveau demandé.
        app.openSettings()
        let toggle = app.switches["settings.lock.biometrics"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        XCTAssertEqual(toggle.value as? String, "1")
        // Avec Plus actif, la section Plus a une ligne de plus : l'interrupteur peut être sous le bord de l'écran.
        for _ in 0..<4 where toggle.frame.minY > app.windows.firstMatch.frame.height * 0.7 { app.swipeUp() }
        // Le défilement doit être fini, sinon le toucher tombe à côté sur une machine chargée (D180).
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: toggle)
        _ = XCTWaiter.wait(for: [settled], timeout: 5)
        // L'interrupteur est à droite de la ligne.
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let off = NSPredicate(format: "value == '0'")
        wait(for: [XCTNSPredicateExpectation(predicate: off, object: toggle)], timeout: 10)
        XCTAssertEqual(toggle.value as? String, "0")
        app.buttons["settings.done"].tap()
        XCTAssertTrue(app.buttons["settings.done"].waitForNonExistence(timeout: 5))

        app.staticTexts["Coffre"].firstMatch.tap()
        type("motdepasse1", into: app.secureTextFields["lock.password"])
        app.buttons["lock.submit"].tap()
        XCTAssertEqual(app.textViews["note.body"].value as? String, "Code 4821")
    }
}
