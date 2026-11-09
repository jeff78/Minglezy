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
        app.leaveNote()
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
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5))
        // Une note sans dossier n'affiche rien sous le titre (D134) : on la range par le menu « … ».
        XCTAssertFalse(app.buttons["note.space"].exists)
        app.buttons["Plus d'actions"].tap()
        app.buttons["Ranger dans"].tap()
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

        // Un appui long sur la ligne suffit, sans passer par un mode. On lâche Pommes en haut de la liste.
        let top = row("Lait", in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.05))
        row("Pommes", in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.6, thenDragTo: top)

        let moved = NSPredicate { _, _ in self.row("Pommes", in: app).frame.minY < self.row("Pain", in: app).frame.minY }
        let reordered = XCTNSPredicateExpectation(predicate: moved, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [reordered], timeout: 8), .completed, "Pommes est passée devant Pain")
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
        app.leaveNote()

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

    /// D111 : choisir plusieurs dossiers dans la liste puis les supprimer d'un coup.
    func testSelectingSeveralFoldersDeletesThemTogether() {
        let app = launch()
        for name in ["Alpha", "Bravo", "Gamma"] { createSpace(named: name, in: app) }

        app.buttons["spaces.options"].tap()
        app.buttons["spaces.select"].tap()
        XCTAssertTrue(app.buttons["spaces.selection.done"].waitForExistence(timeout: 5), "Le mode de choix remplace la barre")
        XCTAssertFalse(app.buttons["spaces.selection.delete"].isEnabled, "Rien n'est choisi : rien à supprimer")

        row("Alpha", in: app).tap()
        row("Bravo", in: app).tap()
        let delete = app.buttons["spaces.selection.delete"]
        XCTAssertTrue(delete.isEnabled)
        XCTAssertTrue(delete.label.contains("2"), "Le bouton dit combien de dossiers partent")
        shot("dossiers-selection")
        delete.tap()

        XCTAssertTrue(app.buttons["spaces.options"].waitForExistence(timeout: 5), "On sort du mode de choix")
        XCTAssertFalse(row("Alpha", in: app).exists)
        XCTAssertFalse(row("Bravo", in: app).exists)
        XCTAssertTrue(row("Gamma", in: app).exists, "Le dossier non choisi reste")
    }

    /// D111 : dans un dossier, une note, une tâche et un sous-dossier se choisissent ensemble.
    func testSelectingEverythingInAFolderEmptiesIt() {
        let app = launch()
        createSpace(named: "Mariage", in: app)
        row("Mariage", in: app).tap()

        let plus = app.buttons["space.add"]
        XCTAssertTrue(plus.waitForExistence(timeout: 5))
        plus.tap()
        app.buttons["Note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("Liste des invités")
        app.leaveNote()

        plus.tap()
        app.buttons["Tâche"].tap()
        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Réserver la salle")
        app.buttons["task.done"].tap()

        plus.tap()
        app.buttons["Dossier"].tap()
        let name = field("space.name", in: app)
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Traiteur")
        app.buttons["space.done"].tap()
        XCTAssertTrue(row("Traiteur", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(row("Réserver la salle", in: app).waitForExistence(timeout: 5))

        app.buttons["Plus d'actions"].tap()
        app.buttons["space.select"].tap()
        XCTAssertTrue(app.buttons["space.selection.done"].waitForExistence(timeout: 5))
        // Un seul élément d'abord : la tâche. La note et le sous-dossier restent.
        row("Réserver la salle", in: app).tap()
        let delete = app.buttons["space.selection.delete"]
        XCTAssertTrue(delete.label.contains("1"))
        delete.tap()
        XCTAssertTrue(app.buttons["Plus d'actions"].waitForExistence(timeout: 5), "On sort du mode de choix")
        XCTAssertFalse(row("Réserver la salle", in: app).waitForExistence(timeout: 2), "La tâche choisie est partie")
        XCTAssertTrue(row("Traiteur", in: app).exists, "Le sous-dossier reste")

        // Puis tout le reste d'un coup.
        app.buttons["Plus d'actions"].tap()
        app.buttons["space.select"].tap()
        app.buttons["space.selection.all"].tap()
        shot("dossier-tout-selectionne")
        app.buttons["space.selection.delete"].tap()
        XCTAssertTrue(app.staticTexts["Ce dossier est vide"].waitForExistence(timeout: 5))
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
