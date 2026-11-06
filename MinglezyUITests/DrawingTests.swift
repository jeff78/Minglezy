import XCTest

/// Dessiner et écrire à la main dans une note (décision D86).
/// La note d'exemple (`-demo-attachments`) porte un dessin parmi ses pièces jointes.
final class DrawingTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func openDemoNote() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-attachments"]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pièces jointes")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "La note d'exemple doit arriver")
        row.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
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

    @MainActor
    private func scrollToDrawingCard(in app: XCUIApplication) -> XCUIElement {
        let card = app.descendants(matching: .any)["note.attachment.drawing"]
        for _ in 0..<4 where !card.exists { app.swipeUp() }
        XCTAssertTrue(card.waitForExistence(timeout: 10), "La carte du dessin doit être affichée")
        return card
    }

    @MainActor
    func testTheDemoDrawingIsShownAsACard() {
        let app = openDemoNote()
        _ = scrollToDrawingCard(in: app)
        snapshot("dessin-carte", app)
    }

    @MainActor
    func testTheAttachMenuOffersDrawing() {
        let app = openDemoNote()
        app.buttons["note.menu.attach"].tap()
        XCTAssertTrue(app.buttons["Dessiner"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTouchingTheCardOpensTheCanvasAndDoneComesBack() {
        let app = openDemoNote()
        scrollToDrawingCard(in: app).tap()
        let done = app.buttons["drawing.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "L'éditeur de dessin doit s'ouvrir")
        XCTAssertFalse(app.buttons["drawing.undo"].isEnabled, "Rien à annuler avant le premier trait")
        snapshot("dessin-toile", app)
        done.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testDrawingAStrokeAddsADrawingToTheNote() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()
        XCTAssertTrue(app.buttons["Nouvelle note"].waitForExistence(timeout: 20))
        app.buttons["Nouvelle note"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))

        app.buttons["note.menu.attach"].tap()
        app.buttons["Dessiner"].tap()
        XCTAssertTrue(app.buttons["drawing.done"].waitForExistence(timeout: 10))

        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.3))
        start.press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: 0.5)))
        let undo = app.buttons["drawing.undo"]
        let enabled = NSPredicate(format: "isEnabled == true")
        wait(for: [XCTNSPredicateExpectation(predicate: enabled, object: undo)], timeout: 10)
        snapshot("dessin-trait", app)

        app.buttons["drawing.done"].tap()
        let card = app.descendants(matching: .any)["note.attachment.drawing"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "Le dessin doit entrer dans la note")
        sleep(1)
        snapshot("dessin-neuf-carte", app)
        // Une ligne en diagonale, plus large que haute : la carte l'est aussi, et n'a plus de légende.
        XCTAssertGreaterThan(card.frame.width, card.frame.height, "La carte suit la forme du papier")
        XCTAssertFalse(app.staticTexts["Touche pour modifier"].exists, "La carte d'un dessin n'a plus de légende")
    }

    @MainActor
    private func openNewDrawing() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()
        XCTAssertTrue(app.buttons["Nouvelle note"].waitForExistence(timeout: 20))
        app.buttons["Nouvelle note"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        app.buttons["note.menu.attach"].tap()
        app.buttons["Dessiner"].tap()
        XCTAssertTrue(app.buttons["drawing.done"].waitForExistence(timeout: 10))
        return app
    }

    /// Garder le doigt posé à la fin du trait redresse la forme (décision D88). La toile annonce la forme reconnue.
    @MainActor
    func testHoldingTheFingerAtTheEndOfAStrokeStraightensIt() {
        let app = openNewDrawing()
        let canvas = app.descendants(matching: .any)["drawing.canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45))
        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 1.2)

        let straightened = NSPredicate(format: "value == %@", "ligne")
        wait(for: [XCTNSPredicateExpectation(predicate: straightened, object: canvas)], timeout: 10)
        snapshot("dessin-redresse", app)
    }

    @MainActor
    func testAStrokeWithoutPausingIsLeftAlone() {
        let app = openNewDrawing()
        let canvas = app.descendants(matching: .any)["drawing.canvas"]
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        start.press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45)))
        XCTAssertTrue(app.buttons["drawing.undo"].isEnabled || app.buttons["drawing.undo"].waitForExistence(timeout: 5))
        // Assez longtemps pour qu'un redressement aurait eu lieu.
        sleep(2)
        XCTAssertNotEqual(canvas.value as? String, "ligne", "Un trait sans pause ne doit pas être redressé")
    }

    @MainActor
    func testClosingWithoutDrawingAddsNothing() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()
        XCTAssertTrue(app.buttons["Nouvelle note"].waitForExistence(timeout: 20))
        app.buttons["Nouvelle note"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))

        app.buttons["note.menu.attach"].tap()
        app.buttons["Dessiner"].tap()
        XCTAssertTrue(app.buttons["drawing.done"].waitForExistence(timeout: 10))
        app.buttons["drawing.done"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["note.attachment.drawing"].exists, "Un dessin sans trait n'entre pas dans la note")
    }
}
