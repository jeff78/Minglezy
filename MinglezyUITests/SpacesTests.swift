import XCTest

@MainActor
final class SpacesTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// Joint une capture d'écran à chaque échec, pour voir ce que l'app affichait.
    override func tearDown() async throws {
        if let run = testRun, run.totalFailureCount > 0 {
            let attachment = XCTAttachment(screenshot: XCUIApplication().screenshot())
            attachment.name = "echec"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        try await super.tearDown()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIApplication().screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()
        return app
    }

    private func field(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    private func row(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// Crée un dossier ou un projet depuis l'onglet Espaces, puis revient à la liste.
    private func createSpace(_ kind: String, named name: String, in app: XCUIApplication) {
        app.tabBars.buttons["Espaces"].tap()
        let plus = app.buttons["Nouvel espace"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        XCTAssertTrue(app.buttons[kind].waitForExistence(timeout: 5))
        app.buttons[kind].tap()
        let nameField = field("space.name", in: app)
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.typeText(name)
        app.buttons["space.done"].tap()
        XCTAssertTrue(row(name, in: app).waitForExistence(timeout: 5), "\(name) doit apparaître dans la liste")
    }

    /// Écrit une note sur l'accueil et la ferme.
    private func createNote(_ text: String, in app: XCUIApplication) {
        app.tabBars.buttons["Accueil"].tap()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText(text)
        app.buttons["note.done"].tap()
    }

    func testCreateFolderAndProjectFromThePlusButton() {
        let app = launch()
        createSpace("Dossier", named: "Voyages", in: app)
        createSpace("Projet", named: "Déménagement", in: app)

        XCTAssertTrue(app.staticTexts["Dossiers"].exists)
        XCTAssertTrue(app.staticTexts["Projets"].exists)
        shot("espaces-liste")
    }

    func testEmptySpacesTabOffersToCreateAFolder() {
        let app = launch()
        app.tabBars.buttons["Espaces"].tap()
        XCTAssertTrue(app.staticTexts["Aucun espace"].waitForExistence(timeout: 5))
        shot("espaces-vide")

        app.buttons["Créer un dossier"].tap()
        let nameField = field("space.name", in: app)
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.typeText("Cuisine")
        app.buttons["space.done"].tap()

        XCTAssertTrue(row("Cuisine", in: app).waitForExistence(timeout: 5))
    }

    func testMoveNoteFromTheEditorInTwoTaps() {
        let app = launch()
        createSpace("Dossier", named: "Idées", in: app)
        createNote("Une belle idée", in: app)

        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Une belle idée")).firstMatch.tap()
        let chip = app.buttons["note.space"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertEqual(chip.label, "Sans espace")
        chip.tap()
        XCTAssertTrue(app.buttons["Idées"].waitForExistence(timeout: 5))
        app.buttons["Idées"].tap()

        XCTAssertTrue(app.buttons["note.space"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["note.space"].label, "Idées", "Le bouton sous le titre montre le nouvel espace")
    }

    func testMoveNoteFromTheContextMenuThenFindItInTheFolder() {
        let app = launch()
        createSpace("Dossier", named: "Lectures", in: app)
        createNote("Résumé du livre", in: app)

        app.tabBars.buttons["Accueil"].tap()
        let noteRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Résumé du livre")).firstMatch
        XCTAssertTrue(noteRow.waitForExistence(timeout: 5))
        noteRow.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Ranger dans"].waitForExistence(timeout: 5))
        app.buttons["Ranger dans"].tap()
        XCTAssertTrue(app.buttons["Lectures"].waitForExistence(timeout: 5))
        app.buttons["Lectures"].tap()

        app.tabBars.buttons["Espaces"].tap()
        XCTAssertTrue(row("Lectures", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(row("Lectures", in: app).label.contains("1 note"), "Le dossier compte sa note")
        row("Lectures", in: app).tap()

        XCTAssertTrue(app.staticTexts["Notes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Résumé du livre")).firstMatch.exists)
        shot("dossier-avec-note")
    }

    func testProjectShowsOpenTasksAboveNotes() {
        let app = launch()
        createSpace("Projet", named: "Mariage", in: app)
        row("Mariage", in: app).tap()

        // Une note, puis une tâche : la vue doit quand même mettre la tâche en premier.
        let plus = app.buttons["space.add"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        app.buttons["Note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("Liste des invités")
        app.buttons["note.done"].tap()

        plus.tap()
        app.buttons["Tâche"].tap()
        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Réserver la salle")
        app.buttons["task.done"].tap()

        let task = row("Réserver la salle", in: app)
        let note = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Liste des invités")).firstMatch
        XCTAssertTrue(task.waitForExistence(timeout: 5))
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertLessThan(task.frame.minY, note.frame.minY, "Les tâches ouvertes passent avant les notes")
        shot("projet")
    }

    func testFavoriteNoteAppearsOnHome() {
        let app = launch()
        createNote("Ma note préférée", in: app)

        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ma note préférée")).firstMatch.tap()
        app.buttons["Plus d'actions"].tap()
        app.buttons["Ajouter aux favoris"].tap()
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.staticTexts["Favoris"].waitForExistence(timeout: 5))
        shot("accueil-favoris")
    }

    func testDeleteThenRestoreFromTheTrash() {
        let app = launch()
        createNote("À récupérer", in: app)

        let noteRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "À récupérer")).firstMatch
        XCTAssertTrue(noteRow.waitForExistence(timeout: 5))
        noteRow.tap()
        app.buttons["Plus d'actions"].tap()
        app.buttons["Supprimer la note"].tap()
        XCTAssertFalse(noteRow.waitForExistence(timeout: 2), "La note a disparu de l'accueil")

        app.tabBars.buttons["Espaces"].tap()
        app.buttons["spaces.trash"].tap()
        let restore = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Restaurer")).firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "La note est dans la corbeille")
        shot("corbeille")
        restore.tap()
        XCTAssertTrue(app.staticTexts["La corbeille est vide"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Accueil"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "À récupérer")).firstMatch.waitForExistence(timeout: 5))
    }

    func testCheckboxLineBecomesATask() {
        let app = launch()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("Courses\n")
        app.buttons["toolbar.checkbox"].tap()
        body.typeText("Acheter du pain")

        app.buttons["Plus d'actions"].tap()
        XCTAssertTrue(app.buttons["Transformer la ligne en tâche"].waitForExistence(timeout: 5))
        app.buttons["Transformer la ligne en tâche"].tap()

        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Acheter du pain", "La tâche reprend le texte de la ligne")
        XCTAssertTrue(app.buttons["Voir la note d'origine"].exists, "La tâche reste liée à sa note")
        app.buttons["task.done"].tap()
        app.buttons["note.done"].tap()

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(row("Acheter du pain", in: app).waitForExistence(timeout: 5))
    }

    func testNoteBecomesAProject() {
        let app = launch()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("Voyage à Rome")

        app.buttons["Plus d'actions"].tap()
        app.buttons["Transformer en projet"].tap()

        let chip = app.buttons["note.space"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "Voyage à Rome"), object: chip)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 5), .completed, "La note est rangée dans son nouveau projet")
        app.buttons["note.done"].tap()

        app.tabBars.buttons["Espaces"].tap()
        XCTAssertTrue(row("Voyage à Rome", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Projets"].exists)
    }
}
