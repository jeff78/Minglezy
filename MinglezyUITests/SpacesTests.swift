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

    /// Crée un dossier depuis l'onglet Dossiers, puis revient à la liste.
    private func createSpace(named name: String, in app: XCUIApplication) {
        app.tabBars.buttons["Dossiers"].tap()
        let plus = app.buttons["Nouveau dossier"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        let nameField = field("space.name", in: app)
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.typeText(name)
        app.buttons["space.done"].tap()
        XCTAssertTrue(row(name, in: app).waitForExistence(timeout: 5), "\(name) doit apparaître dans la liste")
    }

    /// Écrit une note dans l'onglet Notes et la ferme.
    private func createNote(_ text: String, in app: XCUIApplication) {
        app.tabBars.buttons["Notes"].tap()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText(text)
        app.buttons["note.done"].tap()
    }

    func testCreateFoldersFromThePlusButton() {
        let app = launch()
        createSpace(named: "Voyages", in: app)
        createSpace(named: "Déménagement", in: app)

        XCTAssertTrue(row("Voyages", in: app).exists)
        XCTAssertTrue(row("Déménagement", in: app).exists)
        shot("espaces-liste")
    }

    func testEmptySpacesTabOffersToCreateAFolder() {
        let app = launch()
        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.staticTexts["Aucun dossier"].waitForExistence(timeout: 5))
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
        createSpace(named: "Idées", in: app)
        createNote("Une belle idée", in: app)

        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Une belle idée")).firstMatch.tap()
        let chip = app.buttons["note.space"]
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertEqual(chip.label, "Sans dossier")
        chip.tap()
        XCTAssertTrue(app.buttons["Idées"].waitForExistence(timeout: 5))
        app.buttons["Idées"].tap()

        XCTAssertTrue(app.buttons["note.space"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["note.space"].label, "Idées", "Le bouton sous le titre montre le nouveau dossier")
    }

    func testMoveNoteFromTheContextMenuThenFindItInTheFolder() {
        let app = launch()
        createSpace(named: "Lectures", in: app)
        createNote("Résumé du livre", in: app)

        app.tabBars.buttons["Notes"].tap()
        let noteRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Résumé du livre")).firstMatch
        XCTAssertTrue(noteRow.waitForExistence(timeout: 5))
        noteRow.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Ranger dans"].waitForExistence(timeout: 5))
        app.buttons["Ranger dans"].tap()
        XCTAssertTrue(app.buttons["Lectures"].waitForExistence(timeout: 5))
        app.buttons["Lectures"].tap()

        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(row("Lectures", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(row("Lectures", in: app).label.contains("1 note"), "Le dossier compte sa note")
        row("Lectures", in: app).tap()

        XCTAssertTrue(app.staticTexts["Notes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Résumé du livre")).firstMatch.exists)
        shot("dossier-avec-note")
    }

    func testQuickAddBuildsAShoppingList() {
        let app = launch()
        createSpace(named: "Courses", in: app)
        row("Courses", in: app).tap()

        // Un dossier neuf n'a pas de section « Tâches » (D71) : la première tâche passe par le bouton plus.
        XCTAssertFalse(field("space.quickAdd", in: app).exists, "Pas de ligne d'ajout dans un dossier sans tâche")
        let plus = app.buttons["space.add"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        app.buttons["Tâche"].tap()
        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Lait")
        app.buttons["task.done"].tap()

        // La section apparaît avec sa ligne d'ajout. Chaque validation crée une tâche et garde le clavier ouvert.
        let quickAdd = field("space.quickAdd", in: app)
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5), "La ligne d'ajout apparaît avec la première tâche")
        quickAdd.tap()
        quickAdd.typeText("Pain\n")
        quickAdd.typeText("Pommes\n")

        let milk = row("Lait", in: app)
        let bread = row("Pain", in: app)
        let apples = row("Pommes", in: app)
        XCTAssertTrue(milk.waitForExistence(timeout: 5))
        XCTAssertTrue(bread.waitForExistence(timeout: 5))
        XCTAssertTrue(apples.waitForExistence(timeout: 5))
        XCTAssertLessThan(milk.frame.minY, bread.frame.minY, "Les articles gardent l'ordre de saisie")
        XCTAssertLessThan(bread.frame.minY, apples.frame.minY, "Les articles gardent l'ordre de saisie")
        shot("dossier-liste-de-courses")

        // Les tâches sont de vraies tâches : elles se cochent ici et se retrouvent dans l'onglet Tâches.
        app.buttons["Terminer la tâche"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Terminées"].waitForExistence(timeout: 5))
    }

    func testDraggingATaskInAFolderKeepsItsPlace() {
        let app = launch()
        createSpace(named: "Courses", in: app)
        row("Courses", in: app).tap()
        app.buttons["space.add"].tap()
        app.buttons["Tâche"].tap()
        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Lait")
        app.buttons["task.done"].tap()
        let quickAdd = field("space.quickAdd", in: app)
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5))
        quickAdd.tap()
        quickAdd.typeText("Pain\n")
        quickAdd.typeText("Pommes\n")
        XCTAssertTrue(row("Pommes", in: app).waitForExistence(timeout: 5))

        app.buttons["Plus d'actions"].tap()
        XCTAssertTrue(app.buttons["space.reorder"].waitForExistence(timeout: 5), "Le menu propose de réorganiser")
        app.buttons["space.reorder"].tap()
        let handle = app.cells.containing(NSPredicate(format: "label BEGINSWITH %@", "Pommes")).firstMatch
            .buttons.matching(NSPredicate(format: "label CONTAINS[c] 'organ' OR label CONTAINS[c] 'order'")).firstMatch
        XCTAssertTrue(handle.waitForExistence(timeout: 5), "Chaque tâche a sa poignée")
        handle.press(forDuration: 0.6, thenDragTo: row("Lait", in: app))
        app.buttons["space.reorder.done"].tap()

        XCTAssertTrue(row("Pommes", in: app).waitForExistence(timeout: 5))
        XCTAssertLessThan(row("Pommes", in: app).frame.minY, row("Lait", in: app).frame.minY, "Pommes est passée devant Lait")
        XCTAssertLessThan(row("Lait", in: app).frame.minY, row("Pain", in: app).frame.minY, "Les autres gardent leur ordre")
    }

    func testFolderShowsOpenTasksAboveNotes() {
        let app = launch()
        createSpace(named: "Mariage", in: app)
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
        shot("dossier-taches")
    }

    func testFavoriteNoteAppearsInNotes() {
        let app = launch()
        createNote("Ma note préférée", in: app)

        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Ma note préférée")).firstMatch.tap()
        app.buttons["Plus d'actions"].tap()
        app.buttons["Épingler"].tap()
        app.navigationBars.buttons.firstMatch.tap()

        XCTAssertTrue(app.staticTexts["Épinglées"].waitForExistence(timeout: 5))
        shot("notes-epinglees")
    }

    func testDeleteThenRestoreFromTheTrash() {
        let app = launch()
        createNote("À récupérer", in: app)

        let noteRow = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "À récupérer")).firstMatch
        XCTAssertTrue(noteRow.waitForExistence(timeout: 5))
        noteRow.tap()
        app.buttons["Plus d'actions"].tap()
        app.buttons["Supprimer la note"].tap()
        XCTAssertFalse(noteRow.waitForExistence(timeout: 2), "La note a disparu de la liste des notes")

        app.tabBars.buttons["Dossiers"].tap()
        app.buttons["spaces.trash"].tap()
        let restore = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Restaurer")).firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "La note est dans la corbeille")
        shot("corbeille")
        restore.tap()
        XCTAssertTrue(app.staticTexts["Rien n'a été supprimé récemment"].waitForExistence(timeout: 5))

        app.tabBars.buttons["Notes"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "À récupérer")).firstMatch.waitForExistence(timeout: 5))
    }
}
