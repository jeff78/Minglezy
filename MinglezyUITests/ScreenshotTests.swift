import XCTest

/// Produit les captures d'écran de la fiche App Store à partir des données d'exemple (`-demo-data`), **en anglais américain** (D161) :
/// l'app est lancée en anglais (`-AppleLanguages (en) -AppleLocale en_US`) avec les textes d'exemple anglais (`-demo-english`).
///
/// ```
/// TEST_RUNNER_SHOTS_DIR=docs/appstore/screenshots/en-US xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
///   -destination 'platform=iOS Simulator,name=iPhone 18 Pro Max' -only-testing:MinglezyUITests/ScreenshotTests
/// ```
/// App Store Connect ne demande que le 6,9 pouces (iPhone Pro Max, 1320 × 2868), qu'il réduit pour les autres iPhone.
/// Les captures sont aussi jointes au résultat de test. Dix scènes, une par fonction mise en avant (D158, D164) : chaque test en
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
        app.launchArguments = ["-reset-data", "-demo-data", "-demo-english", "-demo-photos", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + extra
        app.launch()
        return app
    }

    /// Montre les notes en galerie (D164) : une vignette avec la photo de chaque note, plus attrayante qu'une liste.
    private func showGallery(_ app: XCUIApplication) {
        app.buttons["notes.options"].tap()
        let gallery = app.buttons["Gallery"]
        XCTAssertTrue(gallery.waitForExistence(timeout: 5))
        gallery.tap()
    }

    /// Laisse finir les animations (retour de la barre, fermeture d'une feuille) avant de photographier.
    private func settle(_ seconds: TimeInterval = 1) {
        _ = XCTWaiter().wait(for: [XCTestExpectation(description: "pause")], timeout: seconds)
    }

    // MARK: - 1 à 5 : la galerie, écrire, agir, ranger, retrouver

    func testGalleryWriteTasksFoldersAndSearch() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Weekend ideas"].waitForExistence(timeout: 10))

        // 1. Les notes en galerie, avec leurs photos.
        showGallery(app)
        let card = app.buttons["Weekend ideas"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        settle(3)  // le temps de charger les vignettes
        snapshot("01-galerie", app)

        // 2. Écrire, avec une photo dans la note.
        card.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5))
        settle(2)
        snapshot("02-ecrire", app)
        app.leaveNote()

        // 3. Les tâches, de la plus urgente à la plus tranquille.
        app.tabBars.buttons["Tasks"].tap()
        let firstTask = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Send chapter 2")).firstMatch
        XCTAssertTrue(firstTask.waitForExistence(timeout: 5))
        settle()
        snapshot("03-taches", app)

        // 4. Les tâches en haut, les notes dessous.
        app.tabBars.buttons["Folders"].tap()
        XCTAssertTrue(app.staticTexts["Lisbon trip"].waitForExistence(timeout: 5))
        app.staticTexts["Lisbon trip"].tap()
        XCTAssertTrue(app.staticTexts["Lisbon itinerary"].firstMatch.waitForExistence(timeout: 5))
        settle(2)
        snapshot("04-dossier", app)

        // 5. Retrouver tout en quelques lettres.
        app.tabBars.buttons["Search"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("plan")
        XCTAssertTrue(app.staticTexts["Chapter 3 plan"].firstMatch.waitForExistence(timeout: 5))
        // Le clavier se range pour montrer tous les résultats, des notes et des tâches.
        field.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        settle(2)
        snapshot("05-recherche", app)
    }

    // MARK: - 6. Le calendrier des tâches

    func testCalendar() {
        let app = launch(["-fake-plus-off", "-fake-calendar"])
        app.tabBars.buttons["Tasks"].tap()
        app.showTasks(asCalendar: true)
        let show = app.buttons["calendar.events.show"]
        XCTAssertTrue(show.waitForExistence(timeout: 8))
        show.tap()
        XCTAssertTrue(app.staticTexts["Team meeting"].waitForExistence(timeout: 5))
        settle()
        snapshot("06-calendrier", app)
    }

    // MARK: - 7. Une note verrouillée dans la galerie (Plus)

    func testLockedNote() {
        let app = launch(["-fake-plus", "-fake-biometrics"])
        app.buttons["New Note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        let title = app.textFields["note.title"]
        title.tap()
        title.typeText("Private journal")
        body.tap()
        body.typeText("What I tell no one.")

        app.buttons["More Actions"].tap()
        app.buttons["note.menu.lock"].tap()
        let password = app.secureTextFields["lock.password"]
        XCTAssertTrue(password.waitForExistence(timeout: 5))
        password.tap()
        password.typeText("motdepasse1")
        let confirmation = app.secureTextFields["lock.confirmation"]
        confirmation.tap()
        confirmation.typeText("motdepasse1")
        app.buttons["lock.submit"].tap()

        let use = app.alerts.buttons["Use Face ID"].firstMatch
        XCTAssertTrue(use.waitForExistence(timeout: 8))
        use.tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        app.buttons["More Actions"].tap()
        app.buttons["note.menu.lockNow"].tap()
        XCTAssertTrue(app.staticTexts["This note is locked."].waitForExistence(timeout: 5))
        // Dans la galerie : un cadenas à la place de la photo, sans le contenu.
        app.leaveNote()
        showGallery(app)
        XCTAssertTrue(app.buttons["Private journal"].waitForExistence(timeout: 5))
        settle(3)
        snapshot("07-verrou", app)
    }

    // MARK: - 8. Calculer et tracer dans une note (Plus)

    func testCalculationsAndGraph() {
        let app = launch(["-fake-plus"])
        app.buttons["New Note"].tap()
        let title = app.textFields["note.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Monthly budget")
        let body = app.textViews["note.body"]
        body.tap()
        body.typeText("rent = 850\nrent × 12 =\ngroceries = 320\n1500 - rent - groceries =\n2x + 3 = 11 ?\n")

        app.buttons["note.menu.attach"].tap()
        app.buttons["Graph"].tap()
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
        snapshot("08-calculs", app)
    }

    // MARK: - 9. Transcrire un son (Plus)

    func testTranscription() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-reset-data", "-demo-attachments", "-fake-transcriber", "-fake-plus", "-demo-english", "-demo-photos",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Attachments")).firstMatch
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
        snapshot("09-transcription", app)
    }

    // MARK: - 10. Le mode sombre

    func testDarkMode() {
        // Ni `-AppleInterfaceStyle`, ni `XCUIDevice.appearance`, ni `simctl ui appearance dark` ne changent l'apparence du simulateur
        // (essayés sur iOS 27) : l'app a son propre argument.
        let app = launch(["-force-dark"])
        XCTAssertTrue(app.staticTexts["Weekend ideas"].waitForExistence(timeout: 10))
        showGallery(app)
        XCTAssertTrue(app.buttons["Weekend ideas"].waitForExistence(timeout: 10))
        settle(3)
        snapshot("10-sombre", app)
    }
}
