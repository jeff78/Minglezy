import XCTest

/// Partage et lecture seule (décision D113). Sans deux comptes iCloud, `-demo-shared` crée deux notes reçues d'une autre personne.
final class SharingTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-shared", "-enable-collaboration"]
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
        // La ligne est lue d'un bloc par VoiceOver (D135) : « Partagée » est dans son libellé, avec le pictogramme à l'écran.
        XCTAssertTrue(row.label.contains("Partagée"), "Une note partagée porte un pictogramme")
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

    /// La collaboration est sortie de la V1 (D151) : sans `-enable-collaboration`, aucune porte d'entrée n'est visible.
    @MainActor
    func testCollaborationIsHiddenInVersionOne() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-shared"]
        app.launch()
        open("Liste de courses", in: app)
        XCTAssertFalse(app.buttons["note.share"].exists, "Pas de bouton « Partagée avec … »")
        app.buttons["Plus d'actions"].tap()
        XCTAssertTrue(app.buttons["note.menu.pin"].waitForExistence(timeout: 5), "Le menu s'ouvre")
        for identifier in ["note.menu.share", "note.menu.invitationLink", "note.menu.activity", "note.menu.versions"] {
            XCTAssertFalse(app.buttons[identifier].exists, "\(identifier) n'existe pas en V1")
        }
    }

    @MainActor
    func testSharingNeedsICloud() {
        let app = launch()
        open("Liste de courses", in: app)
        app.buttons["note.share"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "Sans synchronisation, le partage explique pourquoi")
        snapshot("partage-sans-icloud", app)
    }

    @MainActor
    func testReceivedFolderIsReadOnlyAndCanBeLeft() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-shared-folder", "-enable-collaboration"]
        app.launch()
        app.tabBars.buttons["Dossiers"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Voyage en Sicile")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "Le dossier reçu doit arriver")
        XCTAssertTrue(row.images["Partagé"].exists, "Un dossier partagé porte un pictogramme")
        row.tap()

        XCTAssertTrue(app.buttons["space.share"].waitForExistence(timeout: 10), "Le bouton dit par qui le dossier est partagé")
        XCTAssertTrue(app.staticTexts["space.readOnly"].exists, "Une phrase dit que le dossier se lit seulement")
        snapshot("partage-dossier", app)

        app.buttons["Plus d'actions"].tap()
        XCTAssertTrue(app.buttons["space.menu.leave"].waitForExistence(timeout: 5), "Un dossier reçu se quitte")
        XCTAssertFalse(app.buttons["Supprimer"].exists, "Il ne se supprime pas pour tout le monde")
        XCTAssertFalse(app.buttons["Modifier"].exists, "Et il ne se renomme pas en lecture seule")
        app.buttons["space.menu.leave"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5), "Sans iCloud, quitter explique pourquoi cela échoue")
    }

    @MainActor
    func testNoteInsideAReceivedFolderIsReadOnly() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-shared-folder", "-enable-collaboration"]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Itinéraire")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertTrue(row.label.contains("Partagée"), "Une note d'un dossier partagé est marquée partagée")
        row.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["note.readOnly"].exists)
        XCTAssertFalse(app.textFields["note.title"].isEnabled)
    }

    @MainActor
    func testActivityShowsWhatOthersDidAndHighlightsIt() {
        let app = launch()
        open("Menu du week-end", in: app)
        snapshot("partage-surlignage", app)

        app.buttons["Plus d'actions"].tap()
        XCTAssertTrue(app.buttons["note.menu.activity"].waitForExistence(timeout: 5), "Une note partagée a une page d'activité")
        app.buttons["note.menu.activity"].tap()
        XCTAssertTrue(
            app.staticTexts["Camille a modifié Menu du week-end"].waitForExistence(timeout: 5), "L'activité dit qui a fait quoi")
        XCTAssertTrue(app.switches["activity.notifications"].exists, "On peut couper les notifications")
        snapshot("partage-activite", app)
    }

    @MainActor
    func testMentioningAPerson() {
        let app = launch()
        open("Liste de courses", in: app)
        let body = app.textViews["note.body"]
        body.tap()
        body.typeText(" @")

        let camille = app.buttons["mention.Camille"]
        XCTAssertTrue(camille.waitForExistence(timeout: 5), "Taper @ propose les personnes du partage")
        XCTAssertFalse(app.buttons["mention.Moi"].exists, "On ne se mentionne pas soi-même")
        snapshot("partage-mention-choix", app)
        camille.tap()

        let value = body.value as? String ?? ""
        XCTAssertTrue(value.contains("@Camille"), "La mention est dans la note : \(value)")
        snapshot("partage-mention", app)
    }

    @MainActor
    func testCancellingAMention() {
        let app = launch()
        open("Liste de courses", in: app)
        let body = app.textViews["note.body"]
        body.tap()
        body.typeText(" @")
        XCTAssertTrue(app.buttons["mention.cancel"].waitForExistence(timeout: 5))
        app.buttons["mention.cancel"].tap()
        let value = body.value as? String ?? ""
        XCTAssertFalse(value.contains("@Camille"))
    }

    @MainActor
    func testNoMentionsInAReadOnlyNote() {
        let app = launch()
        open("Menu du week-end", in: app)
        app.textViews["note.body"].tap()
        XCTAssertFalse(app.buttons["mention.Camille"].waitForExistence(timeout: 2))
    }
}
