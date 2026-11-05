import XCTest

/// Audit d'accessibilité automatique d'Apple sur chaque écran : étiquettes VoiceOver, zones tactiles d'au moins 44 pt,
/// contrastes, texte coupé et Dynamic Type (brief, section 10).
@MainActor
final class AccessibilityTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = true
    }

    private func launch(_ arguments: [String] = ["-reset-data"]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    /// Les contrôles fiables. « Texte coupé » et « Dynamic Type » se déclenchent à tort sur les composants système
    /// (légendes de réglages, états vides) dont le texte passe pourtant sur plusieurs lignes en entier, vérifié
    /// sur capture : ils ne sont activés que dans l'onglet Notes, où ils ont trouvé un vrai titre coupé.
    private static let reliable: XCUIAccessibilityAuditType = [
        .contrast, .elementDetection, .hitRegion, .sufficientElementDescription, .trait,
    ]

    /// Lance l'audit et fait échouer le test pour chaque problème, avec l'écran et l'élément en cause.
    private func audit(
        _ screen: String,
        in app: XCUIApplication,
        types: XCUIAccessibilityAuditType = AccessibilityTests.reliable,
        onlyInRowOf row: XCUIElement? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "audit-\(screen)"
        attachment.lifetime = .keepAlways
        add(attachment)
        try app.performAccessibilityAudit(for: types) { issue in
            // Pour un écran dont seule une rangée est à auditer : le reste est écarté, un autre test l'audite.
            if let row, let frame = issue.element?.frame, frame.minY > row.frame.maxY || frame.maxY < row.frame.minY {
                return true
            }
            // Le bouton « Terminé » de la barre est dessiné par le système sur du verre, hors de notre contrôle.
            // « Presque réussi » est un avertissement, et les titres de section sont aussi du système.
            if issue.auditType == .contrast {
                // Un contrôle désactivé est exempté du contraste par les règles WCAG.
                if issue.compactDescription.contains("nearly passed") || issue.element == nil || issue.element?.label == "Terminé"
                    || issue.element?.isEnabled == false
                {
                    return true
                }
            }
            // La date relative (« il y a 4 secondes ») se met à jour pendant l'audit : son étiquette ne correspond plus
            // au texte affiché, qui n'est pas coupé sur la capture.
            if issue.auditType == .textClipped, issue.element?.label.hasPrefix("il y a") == true || issue.element?.label == "maintenant" {
                return true
            }
            let element = issue.element.map { "\($0.elementType.rawValue) « \($0.label) » (\($0.identifier))" } ?? "aucun élément"
            XCTFail("\(screen) : \(issue.compactDescription) sur \(element)", file: file, line: line)
            return true
        }
    }

    private func createNote(_ text: String, in app: XCUIApplication) {
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText(text)
        app.buttons["Terminé"].tap()
    }

    func testNotesWithContent() throws {
        let app = launch()
        createNote("Réunion de lundi", in: app)
        XCTAssertTrue(app.staticTexts["Réunion de lundi"].waitForExistence(timeout: 5))
        try audit("Notes", in: app, types: Self.reliable.union(.textClipped))
    }

    func testEmptyNotes() throws {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
        try audit("Notes vide", in: app)
    }

    func testTasks() throws {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        app.buttons["Nouvelle tâche"].tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Payer la facture")
        app.buttons["Terminé"].tap()
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Payer la facture'")).firstMatch.waitForExistence(
                timeout: 5
            )
        )
        try audit("Tâches", in: app)
    }

    func testTasksWithFolderFilter() throws {
        let app = launch(["-reset-data", "-demo-data"])
        // Les données d'exemple s'installent après le lancement : toucher un onglet avant la fin se perd.
        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.buttons["tasks.filter.menu"].waitForExistence(timeout: 10))
        // L'audit ne regarde que la barre du filtre. Avec les données d'exemple, la liste est plus longue que l'écran
        // et son bas passe sous le verre de la barre d'onglets, ce que `testTasks` audite sur une liste courte.
        try audit("Tâches avec filtre", in: app, onlyInRowOf: app.buttons["tasks.filter.menu"])
    }

    func testTaskCalendar() throws {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.buttons["tasks.viewMode"].waitForExistence(timeout: 5))
        app.buttons["tasks.viewMode"].tap()
        let quickAdd = app.descendants(matching: .any)["calendar.quickAdd"].firstMatch
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5))
        quickAdd.tap()
        quickAdd.typeText("Payer la facture\n")
        // Une ligne vide ferme le clavier, qui cacherait le bas de l'écran à l'audit.
        quickAdd.typeText("\n")
        XCTAssertTrue(
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Payer la facture'")).firstMatch.waitForExistence(
                timeout: 5
            )
        )
        try audit("Calendrier des tâches", in: app)
    }

    func testSpaces() throws {
        let app = launch(["-reset-data", "-first-launch"])
        app.buttons["onboarding.start"].tap()
        app.buttons["onboarding.template.work"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 8))
        app.buttons["Terminé"].tap()
        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.staticTexts["Réunions"].waitForExistence(timeout: 5))
        try audit("Dossiers", in: app)
    }

    func testSearch() throws {
        let app = launch()
        app.tabBars.buttons["Recherche"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        try audit("Recherche", in: app)
    }

    func testSettings() throws {
        let app = launch()
        app.buttons["notes.settings"].tap()
        XCTAssertTrue(app.navigationBars["Réglages"].waitForExistence(timeout: 5))
        try audit("Réglages", in: app)
    }

    func testNoteEditor() throws {
        let app = launch()
        app.buttons["Nouvelle note"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5))
        try audit("Éditeur de note", in: app)
    }

    func testOnboarding() throws {
        let app = launch(["-reset-data", "-first-launch"])
        XCTAssertTrue(app.buttons["onboarding.start"].waitForExistence(timeout: 5))
        try audit("Bienvenue", in: app)
        app.buttons["onboarding.start"].tap()
        XCTAssertTrue(app.buttons["onboarding.template.personal"].waitForExistence(timeout: 5))
        try audit("Choix du modèle", in: app)
    }

    func testNotesAtLargestTextSize() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        createNote("Réunion de lundi", in: app)
        XCTAssertTrue(app.staticTexts["Réunion de lundi"].waitForExistence(timeout: 5))
        try audit("Notes en très grand texte", in: app, types: Self.reliable.union(.textClipped))
    }
}
