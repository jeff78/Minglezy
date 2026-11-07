import XCTest

/// Partage et lecture seule (décision D113). Sans deux comptes iCloud, `-demo-shared` crée deux notes reçues d'une autre personne.
final class SharingTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-shared"]
        app.launch()
        return app
    }

    @MainActor
    private func open(_ title: String, in app: XCUIApplication) {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "La note reçue doit arriver")
        row.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
    }

    @MainActor
    private func snapshot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let directory = ProcessInfo.processInfo.environment["SHOTS_DIR"] {
            try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).png"))
        }
    }

    @MainActor
    func testReceivedNotesShowTheyAreShared() {
        let app = launch()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Menu du week-end")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(row.images["Partagée"].exists, "Une note partagée porte un pictogramme")
        snapshot("partage-liste", app)
    }

    @MainActor
    func testReadOnlyNoteCannotBeEdited() {
        let app = launch()
        open("Menu du week-end", in: app)

        XCTAssertTrue(app.staticTexts["note.readOnly"].exists, "Une phrase dit que la note se lit seulement")
        XCTAssertFalse(app.textFields["note.title"].isEnabled, "Le titre ne se modifie pas")
        app.textViews["note.body"].tap()
        XCTAssertFalse(app.keyboards.element.waitForExistence(timeout: 2), "Le clavier ne s'ouvre pas")
        XCTAssertFalse(app.buttons["toolbar.format"].exists, "La barre de mise en forme n'est pas là non plus")
        XCTAssertTrue(app.buttons["note.share"].exists, "Le bouton dit par qui la note est partagée")
        snapshot("partage-lecture-seule", app)
    }

    @MainActor
    func testWritableReceivedNoteStaysEditable() {
        let app = launch()
        open("Liste de courses", in: app)

        XCTAssertFalse(app.staticTexts["note.readOnly"].exists)
        XCTAssertTrue(app.textFields["note.title"].isEnabled)
        app.textViews["note.body"].tap()
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5), "Avec le droit de modifier, le clavier s'ouvre")
        XCTAssertTrue(app.buttons["toolbar.format"].waitForExistence(timeout: 5), "et la barre de mise en forme avec lui")
    }

    @MainActor
    func testReceivedNoteIsLeftInsteadOfDeleted() {
        let app = launch()
        open("Menu du week-end", in: app)

        app.buttons["Plus d'actions"].tap()
        XCTAssertTrue(app.buttons["note.menu.leave"].waitForExistence(timeout: 5), "Une note reçue se quitte")
        XCTAssertFalse(app.buttons["Supprimer la note"].exists, "Elle ne se supprime pas pour tout le monde")
        XCTAssertFalse(app.buttons["note.menu.lock"].exists, "Elle ne se verrouille pas")
        XCTAssertTrue(app.buttons["note.menu.share"].exists)
    }

    @MainActor
    func testSharingNeedsICloud() {
        let app = launch()
        open("Liste de courses", in: app)
        app.buttons["note.share"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "Sans synchronisation, le partage explique pourquoi")
        snapshot("partage-sans-icloud", app)
    }
}
