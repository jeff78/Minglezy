import XCTest

final class NotesTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Balaie une ligne vers la gauche jusqu'à voir l'action Supprimer, puis la touche.
    /// Le geste ne s'ouvre pas toujours du premier coup dans les tests.
    @MainActor
    private func swipeToDelete(_ row: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 1...3 {
            row.swipeLeft()
            if app.buttons["Supprimer"].waitForExistence(timeout: 2) {
                app.buttons["Supprimer"].tap()
                return
            }
        }
        XCTFail("L'action Supprimer n'est pas apparue après le balayage", file: file, line: line)
    }

    @MainActor
    private func launch(reset: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = reset ? ["-reset-data"] : []
        app.launch()
        return app
    }

    /// Ouvre une nouvelle note et attend que le clavier soit prêt dans le contenu.
    @MainActor
    private func openNewNote(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Le clavier doit s'ouvrir tout seul")
        return body
    }

    /// Enregistre une capture dans le dossier indiqué par SHOTS_DIR, si la variable est définie.
    @MainActor
    private func snapshot(_ name: String, app: XCUIApplication) {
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
    func testNewNoteOpensWithKeyboardAndAppearsInRecents() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)

        body.typeText("Idées pour le week-end")
        app.buttons["Terminé"].tap()

        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testEmptyNoteIsNotKept() {
        let app = launch(reset: true)
        _ = openNewNote(in: app)
        app.buttons["Terminé"].tap()

        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testNoteSurvivesRelaunch() {
        var app = launch(reset: true)
        app.buttons["Nouvelle note"].tap()
        let title = app.textFields["note.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Rendez-vous dentiste")
        app.buttons["Terminé"].tap()
        XCTAssertTrue(app.staticTexts["Rendez-vous dentiste"].waitForExistence(timeout: 5))

        app.terminate()
        app = launch(reset: false)
        XCTAssertTrue(app.staticTexts["Rendez-vous dentiste"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testReopenAndEditExistingNote() {
        let app = launch(reset: true)
        var body = openNewNote(in: app)
        body.typeText("Première version")
        app.buttons["Terminé"].tap()

        app.staticTexts["Première version"].tap()
        body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        snapshot("edit-1-ouverte", app: app)
        // Un appui dans la zone vide sous le texte continue la note à la fin.
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        body.typeText(" corrigée")
        XCTAssertEqual(body.value as? String, "Première version corrigée")
        snapshot("edit-2-apres-saisie", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        snapshot("edit-3-apres-retour", app: app)

        XCTAssertTrue(app.staticTexts["Première version corrigée"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSwipeToDeleteRemovesNote() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("À supprimer")
        app.buttons["Terminé"].tap()

        let row = app.staticTexts["À supprimer"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        swipeToDelete(row, in: app)

        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeleteFromEditorMenu() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("Brouillon")
        app.buttons["Plus d'actions"].tap()
        let delete = app.buttons["Supprimer la note"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()

        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testRichFormattingTour() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)

        app.buttons["Intertitre"].tap()
        body.typeText("Courses\n")
        body.typeText("Pour samedi soir\n")
        app.buttons["Liste à cocher"].tap()
        body.typeText("Pain\nLait\nŒufs")
        snapshot("1-avant-coche", app: app)

        // Coche la deuxième case, en tapant sur la case elle-même.
        let frame = body.frame
        body.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 28, dy: 8 + 24 + 28 + 28 + 14)).tap()
        _ = frame
        snapshot("2-apres-coche", app: app)

        app.buttons["Fermer le clavier"].tap()
        snapshot("3-clavier-ferme", app: app)
        app.buttons["Terminé"].tap()
        XCTAssertTrue(app.staticTexts["Courses"].waitForExistence(timeout: 5))
        snapshot("4-accueil", app: app)
    }
}
