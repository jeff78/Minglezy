import XCTest

@MainActor
final class SearchTests: XCTestCase {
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

    private func createNote(_ text: String, in app: XCUIApplication) {
        app.tabBars.buttons["Notes"].tap()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText(text)
        app.leaveNote()
    }

    private func createTask(_ title: String, in app: XCUIApplication) {
        app.tabBars.buttons["Tâches"].tap()
        app.buttons["Nouvelle tâche"].tap()
        let field = app.descendants(matching: .any)["task.title"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(title)
        app.buttons["task.done"].tap()
    }

    /// Ouvre l'onglet Recherche et tape le texte dans le champ de recherche.
    private func search(_ text: String, in app: XCUIApplication) {
        app.tabBars.buttons["Recherche"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(text)
    }

    private func result(containing text: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    func testSearchIgnoresAccents() {
        let app = launch()
        createNote("Réunion à l'école", in: app)
        createNote("Liste de courses", in: app)

        search("ecole", in: app)

        XCTAssertTrue(result(containing: "Réunion", in: app).waitForExistence(timeout: 5), "« ecole » trouve « école »")
        XCTAssertFalse(result(containing: "courses", in: app).exists, "Les autres notes n'apparaissent pas")
        shot("recherche-resultats")
    }

    func testSearchWithoutResultSaysSo() {
        let app = launch()
        createNote("Une note quelconque", in: app)

        search("zzzzqx", in: app)

        let message = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Aucun résultat")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 5))
        shot("recherche-vide")
    }

    func testSearchFindsTasksAndOpensThem() {
        let app = launch()
        createTask("Appeler le dentiste", in: app)

        search("dentis", in: app)

        let found = result(containing: "dentiste", in: app)
        XCTAssertTrue(found.waitForExistence(timeout: 5), "Un début de mot suffit")
        XCTAssertTrue(app.staticTexts["Tâches"].exists)
        found.tap()
        let title = app.descendants(matching: .any)["task.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "Toucher une tâche trouvée l'ouvre")
        XCTAssertEqual(title.value as? String, "Appeler le dentiste")
    }

    func testOpenANoteFromTheResults() {
        let app = launch()
        createNote("Idée de cadeau pour Maman", in: app)

        search("cadeau", in: app)

        let found = result(containing: "cadeau", in: app)
        XCTAssertTrue(found.waitForExistence(timeout: 5))
        found.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5), "Toucher une note trouvée l'ouvre")
    }

    func testTagPillSearchesOnlyTaggedNotes() {
        let app = launch()
        createNote("Séjour en Grèce #voyage", in: app)
        createNote("Réserver le voyage de Paul", in: app)

        app.tabBars.buttons["Recherche"].tap()
        let pill = app.buttons["search.tag.voyage"]
        XCTAssertTrue(pill.waitForExistence(timeout: 5), "Les étiquettes sont proposées quand le champ est vide")
        shot("recherche-etiquettes")
        pill.tap()

        XCTAssertTrue(result(containing: "Grèce", in: app).waitForExistence(timeout: 5), "La note étiquetée est trouvée")
        XCTAssertFalse(result(containing: "Paul", in: app).exists, "Une note qui cite seulement le mot n'est pas trouvée")
        shot("recherche-par-etiquette")
    }

    func testTypingAHashSuggestsTags() {
        let app = launch()
        createNote("Séjour en Grèce #voyage", in: app)

        search("#voy", in: app)

        let suggestion = app.buttons.matching(NSPredicate(format: "label == %@", "#voyage")).firstMatch
        XCTAssertTrue(suggestion.waitForExistence(timeout: 5), "L'étiquette est proposée sous le champ")
        shot("recherche-suggestion")
        suggestion.tap()
        XCTAssertTrue(result(containing: "Grèce", in: app).waitForExistence(timeout: 5))
    }

    /// Le champ de recherche est visible dès l'ouverture de l'onglet, et le reste quand la liste des étiquettes défile.
    func testSearchFieldIsShownWithoutPullingTheList() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-many-tags"]
        app.launch()
        app.tabBars.buttons["Recherche"].tap()
        XCTAssertTrue(app.buttons["search.tags.all"].waitForExistence(timeout: 10), "Les étiquettes sont à parcourir")

        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(field.isHittable, "Le champ se voit sans tirer la liste")
        shot("recherche-champ-visible")

        app.collectionViews.firstMatch.swipeUp()
        XCTAssertTrue(field.isHittable, "Le champ reste visible quand la liste défile")
    }
}
