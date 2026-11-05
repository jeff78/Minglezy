import XCTest

@MainActor
final class OnboardingTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func shot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Passe la bienvenue et choisit un modèle.
    private func chooseTemplate(_ template: String, in app: XCUIApplication) {
        let start = app.buttons["onboarding.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 5), "La bienvenue s'affiche au premier lancement")
        XCTAssertFalse(app.tabBars.firstMatch.exists, "Pas d'onglets pendant la bienvenue")
        shot("bienvenue", app)
        start.tap()
        let card = app.buttons["onboarding.template.\(template)"]
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        shot("modeles", app)
        card.tap()
    }

    func testFirstLaunchWelcomeTemplateThenFirstNote() {
        let app = launch(["-reset-data", "-first-launch"])
        chooseTemplate("personal", in: app)

        // Direct dans une note vide, clavier ouvert.
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 8), "La première note s'ouvre toute seule")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        body.typeText("Ma première note")
        app.buttons["Terminé"].tap()

        XCTAssertTrue(app.staticTexts["Ma première note"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Bienvenue dans Minglezy"].exists, "La note d'exemple du modèle est dans les récentes")

        app.tabBars.buttons["Dossiers"].tap()
        for name in ["Maison", "Santé", "Loisirs"] {
            XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5), "Dossier du modèle manquant \(name)")
        }
        shot("apres-modele", app)
    }

    func testEmptyTemplateCreatesNothing() {
        let app = launch(["-reset-data", "-first-launch"])
        chooseTemplate("empty", in: app)

        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 8))
        app.buttons["Terminé"].tap()

        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.staticTexts["Aucun dossier"].waitForExistence(timeout: 5))
    }

    func testWelcomeIsShownOnlyOnce() {
        var app = launch(["-reset-data", "-first-launch"])
        chooseTemplate("empty", in: app)
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 8))
        app.buttons["Terminé"].tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))

        app.terminate()
        app = launch([])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5), "Les onglets s'affichent tout de suite au lancement suivant")
        XCTAssertFalse(app.buttons["onboarding.start"].exists)
    }

    // MARK: - Suggestions

    private func writeNote(_ text: String, in app: XCUIApplication) {
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        body.typeText(text)
        app.buttons["Terminé"].tap()
    }

    func testDateInTheNoteSuggestsATaskWithDueDate() {
        let app = launch(["-reset-data"])
        writeNote("Dentiste 2030-05-14", in: app)

        let banner = app.otherElements["suggestion.banner"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "Une suggestion discrète apparaît à la sortie de la note")
        XCTAssertTrue(app.staticTexts["Créer une tâche pour le 14 mai 2030 ?"].exists)
        shot("suggestion-date", app)

        app.buttons["suggestion.accept"].tap()
        XCTAssertFalse(banner.waitForExistence(timeout: 2))

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.staticTexts["Dentiste 2030-05-14"].waitForExistence(timeout: 5), "La tâche est créée")
    }

    func testIgnoredSuggestionDoesNotComeBack() {
        let app = launch(["-reset-data"])
        writeNote("Dentiste 2030-05-14", in: app)
        XCTAssertTrue(app.buttons["suggestion.ignore"].waitForExistence(timeout: 5))
        app.buttons["suggestion.ignore"].tap()
        XCTAssertFalse(app.buttons["suggestion.accept"].waitForExistence(timeout: 2), "Ignorer ferme le bandeau")

        // La même note, modifiée à nouveau, ne reçoit plus la même suggestion.
        app.staticTexts["Dentiste 2030-05-14"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        body.typeText(" matin")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertFalse(app.buttons["suggestion.accept"].waitForExistence(timeout: 3))
    }

    func testTitleKeywordSuggestsTheMatchingFolder() {
        let app = launch(["-reset-data", "-first-launch"])
        chooseTemplate("personal", in: app)

        let title = app.textFields["note.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        title.tap()
        title.typeText("Peinture de la maison")
        app.buttons["Terminé"].tap()

        XCTAssertTrue(app.staticTexts["Ranger cette note dans « Maison » ?"].waitForExistence(timeout: 5))
        app.buttons["suggestion.accept"].tap()

        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.staticTexts["1 note"].waitForExistence(timeout: 5), "La note est rangée dans le dossier Maison")
    }

    func testNoSuggestionForAPlainNote() {
        let app = launch(["-reset-data"])
        writeNote("Une pensée du jour", in: app)
        XCTAssertTrue(app.staticTexts["Une pensée du jour"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["suggestion.accept"].waitForExistence(timeout: 2))
    }
}
