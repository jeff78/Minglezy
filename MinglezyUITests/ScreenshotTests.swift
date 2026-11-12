import XCTest

/// Produit les captures d'écran de la fiche App Store à partir des données d'exemple (`-demo-data`).
///
/// ```
/// TEST_RUNNER_SHOTS_DIR=docs/appstore/screenshots/6.9 xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
///   -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' -only-testing:MinglezyUITests/ScreenshotTests
/// ```
/// App Store Connect ne demande que le 6,9 pouces (iPhone Pro Max, 1320 × 2868), qu'il réduit pour les autres iPhone.
/// Les captures sont aussi jointes au résultat de test. Dix scènes, une par fonction mise en avant (D158) : chaque test en
/// produit une, dans l'ordre de la fiche. Les fonctions de Minglezy Plus (verrou, calculs, graphiques, transcription) sont
/// obtenues avec `-fake-plus`, comme dans les autres tests.
@MainActor
final class ScreenshotTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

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

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-data"] + extra
        app.launch()
        return app
    }

    /// Laisse finir les animations (retour de la barre, fermeture d'une feuille) avant de photographier.
    private func settle(_ seconds: TimeInterval = 1) {
        _ = XCTWaiter().wait(for: [XCTestExpectation(description: "pause")], timeout: seconds)
    }

    // MARK: - Les quatre premières : écrire, ranger, agir, retrouver

    func testWriteTasksFoldersAndSearch() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 10))

        // 1. Écrire tout de suite.
        app.staticTexts["Idées pour le week-end"].firstMatch.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5))
        settle()
        snapshot("01-ecrire", app)
        app.leaveNote()

        // 2. Les tâches en haut, les notes dessous.
        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.staticTexts["Voyage à Lisbonne"].waitForExistence(timeout: 5))
        app.staticTexts["Voyage à Lisbonne"].tap()
        XCTAssertTrue(app.staticTexts["Itinéraire Lisbonne"].firstMatch.waitForExistence(timeout: 5))
        settle()
        snapshot("02-dossier", app)

        // 3. Les tâches, de la plus urgente à la plus tranquille.
        app.tabBars.buttons["Tâches"].tap()
        let firstTask = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Rendre le chapitre 2")).firstMatch
        XCTAssertTrue(firstTask.waitForExistence(timeout: 5))
        settle()
        snapshot("03-taches", app)

        // 4. Retrouver tout en quelques lettres.
        app.tabBars.buttons["Recherche"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("plan")
        XCTAssertTrue(app.staticTexts["Plan du chapitre 3"].firstMatch.waitForExistence(timeout: 5))
        // Le clavier se range pour montrer tous les résultats, des notes et des tâches.
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        settle()
        snapshot("04-recherche", app)
    }

    // MARK: - 5. Le calendrier des tâches

    func testCalendar() {
        let app = launch(["-fake-plus-off", "-fake-calendar"])
        app.tabBars.buttons["Tâches"].tap()
        app.showTasks(asCalendar: true)
        let show = app.buttons["calendar.events.show"]
        XCTAssertTrue(show.waitForExistence(timeout: 8))
        show.tap()
        XCTAssertTrue(app.staticTexts["Réunion d'équipe"].waitForExistence(timeout: 5))
        settle()
        snapshot("05-calendrier", app)
    }

    // MARK: - 6. Une note verrouillée (Plus)

    func testLockedNote() {
        let app = launch(["-fake-plus", "-fake-biometrics"])
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        let title = app.textFields["note.title"]
        title.tap()
        title.typeText("Journal privé")
        body.tap()
        body.typeText("Ce que je ne dis à personne.")

        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lock"].tap()
        let password = app.secureTextFields["lock.password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("motdepasse1")
        let confirmation = app.secureTextFields["lock.confirmation"]
        confirmation.tap()
        confirmation.typeText("motdepasse1")
        app.buttons["lock.submit"].tap()

        let use = app.alerts.buttons["Utiliser Face ID"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 8))
        use.tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lockNow"].tap()
        XCTAssertTrue(app.staticTexts["Cette note est verrouillée."].waitForExistence(timeout: 5))
        // Dans la liste : le titre et un cadenas, sans le contenu.
        app.leaveNote()
        XCTAssertTrue(app.staticTexts["Journal privé"].waitForExistence(timeout: 5))
        settle()
        snapshot("06-verrou", app)
    }

    // MARK: - 7. Calculer et tracer dans une note (Plus)

    func testCalculationsAndGraph() {
        let app = launch(["-fake-plus"])
        app.buttons["Nouvelle note"].tap()
        let title = app.textFields["note.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Budget du mois")
        let body = app.textViews["note.body"]
        body.tap()
        body.typeText("loyer = 850\nloyer × 12 =\n2x + 3 = 11 ?\n")

        app.buttons["note.menu.attach"].tap()
        app.buttons["Graphique"].tap()
        let field = app.textFields["graph.function"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("f(x) = sin(x)")
        XCTAssertTrue(app.descendants(matching: .any)["graph.preview"].waitForExistence(timeout: 5))
        app.buttons["graph.done"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["note.attachment.graph"].waitForExistence(timeout: 10))
        // Le clavier se range pour montrer le calcul, l'équation et la courbe d'un coup.
        let dismiss = app.buttons["toolbar.dismiss"]
        if dismiss.exists { dismiss.tap() }
        settle()
        snapshot("07-calculs", app)
    }

    // MARK: - 8. Transcrire un son (Plus)

    func testTranscription() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-attachments", "-fake-transcriber", "-fake-plus"]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pièces jointes")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        let card = app.descendants(matching: .any)["note.attachment.audio"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.press(forDuration: 1.2)
        app.buttons["Transcription"].tap()
        let start = app.buttons["transcript.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.staticTexts["transcript.text"].waitForExistence(timeout: 10))
        settle()
        snapshot("08-transcription", app)
    }

    // MARK: - 9. Tes données, à toi : les réglages

    func testSettings() {
        let app = launch(["-fake-plus-off", "-fake-sync"])
        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 10))
        app.openSettings()
        XCTAssertTrue(app.navigationBars["Réglages"].waitForExistence(timeout: 5))
        settle()
        snapshot("09-reglages", app)
    }

    // MARK: - 10. Le mode sombre

    func testDarkMode() {
        let app = launch(["-AppleInterfaceStyle", "Dark"])
        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 10))
        settle()
        snapshot("10-sombre", app)
    }
}
