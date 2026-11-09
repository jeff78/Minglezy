import XCTest

/// Organiser ses notes : étiquettes, filtre, dossiers intelligents, tri, galerie, sélection, dossiers épinglés et
/// notes supprimées récemment (décisions D80 et D81). Les données d'exemple portent les étiquettes #voyage, #maison,
/// #travail, #weekend et #idées.
final class OrganizationTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    private func launchWithDemoData() -> XCUIApplication {
        let app = XCUIApplication()
        // Les dossiers intelligents sont une fonction Plus (D127) : ces parcours testent le filtre, pas l'abonnement.
        app.launchArguments = ["-reset-data", "-demo-data", "-fake-plus"]
        app.launch()
        XCTAssertTrue(row("Itinéraire Lisbonne", in: app).waitForExistence(timeout: 20), "Les données d'exemple doivent arriver")
        return app
    }

    @MainActor
    private func row(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// Une ligne de la liste en mode sélection : ce n'est plus un bouton mais une cellule.
    @MainActor
    private func selectableRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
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

    /// Ouvre le menu « Options » de la liste et touche une entrée.
    @MainActor
    private func chooseOption(_ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.buttons["notes.options"].tap()
        // Le tri est dans le sous-menu « Trier par », comme dans Notes (D132).
        let sortChoices = ["Titre", "Date de modification", "Date de création", "De A à Z", "De Z à A", "Du plus récent", "Du plus ancien"]
        if sortChoices.contains(name) {
            app.buttons["notes.sort"].tap()
        }
        let entry = app.buttons[name]
        XCTAssertTrue(entry.waitForExistence(timeout: 5), "Le menu Options n'a pas proposé « \(name) »", file: file, line: line)
        entry.tap()
    }

    @MainActor
    func testFilterByTagThenSaveItAsASmartFolder() {
        let app = launchWithDemoData()

        app.openNoteFilter()
        XCTAssertTrue(app.buttons["tag.chip.voyage"].waitForExistence(timeout: 5))
        app.buttons["tag.chip.voyage"].tap()
        snapshot("filtre-etiquette", app)
        app.buttons["filter.done"].tap()

        XCTAssertTrue(app.otherElements["filter.summary"].waitForExistence(timeout: 5), "Un filtre posé se voit")
        XCTAssertTrue(row("Itinéraire Lisbonne", in: app).exists)
        XCTAssertFalse(row("Liste de courses", in: app).exists, "Le filtre cache les autres notes")

        // On garde le filtre en dossier intelligent.
        app.openNoteFilter()
        let save = app.buttons["filter.save"]
        for _ in 0..<4 where !save.exists { app.swipeUp() }
        save.tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText("Voyages")
        app.alerts.buttons["Enregistrer"].tap()
        XCTAssertFalse(app.buttons["filter.done"].waitForExistence(timeout: 3), "La feuille se ferme")

        app.buttons["filter.summary.clear"].tap()
        XCTAssertTrue(row("Liste de courses", in: app).waitForExistence(timeout: 5), "Effacer remet toutes les notes")

        app.tabBars.buttons["Dossiers"].tap()
        let smart = row("Voyages", in: app)
        XCTAssertTrue(smart.waitForExistence(timeout: 10), "Le dossier intelligent est dans la liste des dossiers")
        XCTAssertTrue(app.buttons["tag.open.voyage"].exists, "Les étiquettes sont dans la liste des dossiers")
        snapshot("dossiers-intelligents-etiquettes", app)
        smart.tap()
        XCTAssertTrue(row("Itinéraire Lisbonne", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(row("Liste de courses", in: app).exists)
        snapshot("dossier-intelligent", app)

        // Un dossier intelligent se supprime sans toucher aux notes.
        app.buttons["notes.options"].tap()
        app.buttons["Supprimer le dossier intelligent"].tap()
        app.buttons["Supprimer"].tap()
        XCTAssertTrue(app.buttons["tag.open.voyage"].waitForExistence(timeout: 10), "On revient à la liste des dossiers")
        XCTAssertFalse(row("Voyages", in: app).exists)
        app.tabBars.buttons["Notes"].tap()
        XCTAssertTrue(row("Itinéraire Lisbonne", in: app).waitForExistence(timeout: 5), "La note est toujours là")
    }

    @MainActor
    func testOpenATagFromTheFoldersList() {
        let app = launchWithDemoData()
        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.buttons["tag.open.maison"].waitForExistence(timeout: 10))
        app.buttons["tag.open.maison"].tap()
        XCTAssertTrue(row("Liste de courses", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(row("Itinéraire Lisbonne", in: app).exists)
        XCTAssertTrue(app.staticTexts["#maison"].exists, "Le titre est l'étiquette")
    }

    @MainActor
    func testSortByTitleAndGalleryLayout() {
        let app = launchWithDemoData()

        chooseOption("Titre", in: app)
        let compte = row("Compte rendu", in: app)
        let courses = row("Liste de courses", in: app)
        let plan = row("Plan du chapitre", in: app)
        XCTAssertTrue(compte.waitForExistence(timeout: 5))
        XCTAssertLessThan(compte.frame.minY, courses.frame.minY, "Par titre, C avant L")
        XCTAssertLessThan(courses.frame.minY, plan.frame.minY, "Par titre, L avant P")

        chooseOption("De Z à A", in: app)
        XCTAssertLessThan(row("Plan du chapitre", in: app).frame.minY, row("Liste de courses", in: app).frame.minY)

        chooseOption("Galerie", in: app)
        XCTAssertTrue(app.buttons["Liste de courses"].waitForExistence(timeout: 5), "Une vignette par note")
        snapshot("galerie", app)

        // Le choix est retenu : on rouvre l'app et la galerie est toujours là.
        app.terminate()
        let again = XCUIApplication()
        again.launch()
        XCTAssertTrue(again.buttons["Liste de courses"].waitForExistence(timeout: 20))
        chooseOption("Liste", in: again)
        chooseOption("Date de modification", in: again)
    }

    @MainActor
    func testSelectSeveralNotesAndDeleteThemThenEmptyTheTrash() {
        let app = launchWithDemoData()

        app.buttons["notes.options"].tap()
        app.buttons["notes.select"].tap()
        selectableRow("Liste de courses", in: app).tap()
        selectableRow("Plan du chapitre", in: app).tap()
        snapshot("selection", app)
        app.buttons["notes.selection.delete"].tap()
        XCTAssertFalse(row("Liste de courses", in: app).waitForExistence(timeout: 3), "Les notes choisies disparaissent")
        XCTAssertFalse(row("Plan du chapitre", in: app).exists)
        XCTAssertTrue(row("Itinéraire Lisbonne", in: app).exists, "Les autres restent")

        app.tabBars.buttons["Dossiers"].tap()
        app.buttons["spaces.trash"].tap()
        XCTAssertTrue(app.navigationBars["Suppressions récentes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Liste de courses"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Plan du chapitre")).firstMatch.exists)
        snapshot("supprimees-recemment", app)

        app.buttons["trash.options"].tap()
        app.buttons["trash.empty"].tap()
        // Le menu s'est refermé : le seul « Tout supprimer » visible est celui de la confirmation.
        let confirmation = app.buttons.matching(NSPredicate(format: "label == %@", "Tout supprimer")).firstMatch
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5), "La confirmation est demandée")
        confirmation.tap()
        XCTAssertTrue(app.staticTexts["Rien n'a été supprimé récemment"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testChooseSeveralInTheTrashThenDeleteThemForGood() {
        let app = launchWithDemoData()

        app.buttons["notes.options"].tap()
        app.buttons["notes.select"].tap()
        selectableRow("Liste de courses", in: app).tap()
        selectableRow("Plan du chapitre", in: app).tap()
        selectableRow("Itinéraire Lisbonne", in: app).tap()
        app.buttons["notes.selection.delete"].tap()

        app.tabBars.buttons["Dossiers"].tap()
        app.buttons["spaces.trash"].tap()
        app.buttons["trash.options"].tap()
        app.buttons["trash.select"].tap()

        selectableRow("Liste de courses", in: app).tap()
        selectableRow("Plan du chapitre", in: app).tap()
        app.buttons["trash.selection.actions"].tap()
        app.buttons["trash.selection.delete"].tap()
        let confirm = app.buttons["Supprimer 2 éléments pour de bon"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "La suppression définitive demande confirmation")
        confirm.tap()

        XCTAssertFalse(selectableRow("Liste de courses", in: app).waitForExistence(timeout: 3), "Les notes choisies sont effacées")
        XCTAssertFalse(selectableRow("Plan du chapitre", in: app).exists)
        XCTAssertTrue(selectableRow("Itinéraire Lisbonne", in: app).exists, "Ce qui n'était pas choisi reste à la corbeille")
    }

    @MainActor
    func testSelectSeveralNotesAndPinThem() {
        let app = launchWithDemoData()
        app.buttons["notes.options"].tap()
        app.buttons["notes.select"].tap()
        selectableRow("Liste de courses", in: app).tap()
        selectableRow("Compte rendu", in: app).tap()
        app.buttons["notes.selection.pin"].tap()
        // Épinglées en tête : « Compte rendu » passe devant « Plan du chapitre », qui reste dans les autres.
        let compte = row("Compte rendu", in: app)
        XCTAssertTrue(compte.waitForExistence(timeout: 5))
        XCTAssertLessThan(compte.frame.minY, row("Plan du chapitre", in: app).frame.minY)
        XCTAssertTrue(app.staticTexts["Épinglées"].exists)
    }

    @MainActor
    func testMoveSeveralNotesToAFolder() {
        let app = launchWithDemoData()
        app.buttons["notes.options"].tap()
        app.buttons["notes.select"].tap()
        selectableRow("Plan du chapitre", in: app).tap()
        selectableRow("Compte rendu", in: app).tap()
        app.buttons["notes.selection.move"].tap()
        XCTAssertTrue(app.buttons["Maison"].waitForExistence(timeout: 5))
        app.buttons["Maison"].tap()

        app.tabBars.buttons["Dossiers"].tap()
        row("Maison", in: app).tap()
        XCTAssertTrue(row("Plan du chapitre", in: app).waitForExistence(timeout: 5), "Les notes rangées sont dans le dossier")
        XCTAssertTrue(row("Compte rendu", in: app).exists)
        XCTAssertTrue(row("Liste de courses", in: app).exists)
    }

    @MainActor
    func testPinAFolderToTheTop() {
        let app = launchWithDemoData()
        app.tabBars.buttons["Dossiers"].tap()
        let folder = row("Mémoire de master", in: app)
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Épingler"].waitForExistence(timeout: 5))
        app.buttons["Épingler"].tap()
        XCTAssertTrue(app.staticTexts["Épinglés"].waitForExistence(timeout: 5), "Une section des dossiers épinglés apparaît")
        snapshot("dossier-epingle", app)

        // Le dossier épinglé est le premier de la liste, avant « Maison » qui le précédait.
        let firstFolderRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mémoire de master'")).element(boundBy: 0)
        XCTAssertLessThan(firstFolderRow.frame.minY, row("Maison", in: app).frame.minY)

        folder.press(forDuration: 1.0)
        app.buttons["Désépingler"].tap()
        XCTAssertFalse(app.staticTexts["Épinglés"].waitForExistence(timeout: 3))
    }

    @MainActor
    func testManyTagsCollapseIntoACompleteListWithSearch() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-many-tags"]
        app.launch()
        app.tabBars.buttons["Dossiers"].tap()

        // Les plus utilisées en pastilles, le reste derrière « Toutes les étiquettes ».
        XCTAssertTrue(app.buttons["tags.all"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["tag.open.étiquette01"].exists, "La plus utilisée est en pastille")
        XCTAssertFalse(app.buttons["tag.open.étiquette50"].exists, "La moins utilisée n'y est pas")
        snapshot("etiquettes-nombreuses", app)

        app.buttons["tags.all"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        search.tap()
        search.typeText("etiquette50")
        XCTAssertTrue(app.buttons["tag.row.étiquette50"].waitForExistence(timeout: 5), "La recherche ignore les accents")
        XCTAssertFalse(app.buttons["tag.row.étiquette01"].exists)
        snapshot("etiquettes-recherche", app)
        app.buttons["tag.row.étiquette50"].tap()
        XCTAssertTrue(app.staticTexts["Note étiquetée 50"].waitForExistence(timeout: 5), "Les notes de l'étiquette s'ouvrent")
    }

    @MainActor
    func testPickSeveralTagsFromTheCompleteListInTheFilter() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-many-tags"]
        app.launch()
        app.openNoteFilter()
        let all = app.buttons["filter.allTags"]
        for _ in 0..<3 where !all.exists { app.swipeUp() }
        XCTAssertTrue(all.exists, "Le filtre renvoie à la liste complète")
        XCTAssertFalse(app.buttons["tag.chip.étiquette50"].exists)
        all.tap()
        // Sans la recherche : on fait défiler jusqu'à l'étiquette, peu utilisée donc en bas de la liste.
        let row = app.buttons["tag.row.étiquette49"]
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        row.tap()
        snapshot("etiquettes-choix", app)
        app.navigationBars["Étiquettes"].buttons.firstMatch.tap()
        // Le choix reste visible dans le filtre, même s'il est peu utilisé.
        XCTAssertTrue(app.buttons["tag.chip.étiquette49"].waitForExistence(timeout: 5))
        app.buttons["filter.done"].tap()
        XCTAssertTrue(app.otherElements["filter.summary"].waitForExistence(timeout: 5))
    }
}
