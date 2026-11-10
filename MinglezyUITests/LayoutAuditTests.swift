import XCTest

/// Audit d'affichage dans chaque langue (jalon L4, décision D143).
///
/// Chaque langue a sa classe, pour que les simulateurs se partagent les langues en parallèle. Chaque test lance l'app
/// dans la langue et la région de sa classe, à une taille de texte, et parcourt les écrans denses en naviguant par
/// identifiants, jamais par libellés. À chaque écran, il garde une capture et relève :
/// - les textes coupés vus par l'audit d'Apple (`textClipped`),
/// - les textes qui sortent de l'écran sur le côté,
/// - les textes qui en chevauchent un autre.
///
/// Les relevés ne font pas échouer le test : l'audit d'Apple se trompe sur certains composants système (D37), et
/// un relevé se confirme sur la capture. Ils sont joints au résultat et, avec `LAYOUT_DIR`, écrits sur le disque :
///
/// ```
/// TEST_RUNNER_LAYOUT_DIR=/chemin/audit xcodebuild test -project Minglezy.xcodeproj -scheme Minglezy \
///   -destination 'platform=iOS Simulator,name=iPhone SE (3rd generation)' -only-testing:MinglezyUITests/LayoutAuditGerman
/// ```
@MainActor
class LayoutAuditTests: XCTestCase {
    /// La langue et la région de la classe. La classe de base n'a pas de langue et ne lance rien.
    class var language: (code: String, locale: String)? { nil }

    private var app: XCUIApplication!
    private var size = ""
    private var findings: [String] = []

    override func setUp() async throws {
        // Un écran qui ne s'ouvre pas ne cache pas les suivants.
        continueAfterFailure = true
        try XCTSkipIf(Self.language == nil, "La classe de base n'a pas de langue")
    }

    override func tearDown() async throws {
        guard let language = Self.language else { return }
        let report = findings.isEmpty ? "Rien à signaler\n" : findings.joined(separator: "\n") + "\n"
        let attachment = XCTAttachment(string: report)
        attachment.name = "releves-\(language.code)-\(size)"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let directory = Self.directory(language: language.code, size: size) {
            try? report.write(to: directory.appendingPathComponent("releves.txt"), atomically: true, encoding: .utf8)
        }
    }

    // MARK: - Tailles de texte

    /// La taille par défaut.
    func testDefaultTextSize() throws { try run(size: "L") }

    /// La plus grande taille du réglage Luminosité et affichage.
    func testLargestTextSize() throws { try run(size: "XXXL") }

    /// La plus grande taille des réglages d'accessibilité.
    func testLargestAccessibilityTextSize() throws { try run(size: "AccessibilityXXXL") }

    // MARK: - Parcours

    private func run(size: String) throws {
        self.size = size
        try emptyScreens()
        try welcomeAndNotes()
        try tasksAndCalendar()
    }

    private func launch(_ arguments: [String]) {
        guard let language = Self.language else { return }
        app?.terminate()
        app = XCUIApplication()
        app.launchArguments =
            arguments + [
                "-AppleLanguages", "(\(language.code))",
                "-AppleLocale", language.locale,
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
            ]
        app.launch()
    }

    /// Les écrans vides des notes, des dossiers et de la recherche, qui défilent quand ils ne tiennent plus (D143).
    private func emptyScreens() throws {
        launch(["-reset-data"])
        XCTAssertTrue(app.buttons["notes.empty.create"].waitForExistence(timeout: 15))
        try check("00-notes-vide")
        tab(0)
        XCTAssertTrue(app.buttons["spaces.options"].waitForExistence(timeout: 5))
        try check("00-dossiers-vide")
        tab(3)
        try check("00-recherche-vide")
    }

    /// Bienvenue, modèle, note, liste des notes, dossiers, recherche, réglages et Plus.
    private func welcomeAndNotes() throws {
        launch(["-reset-data", "-first-launch", "-fake-plus-off"])
        let start = app.buttons["onboarding.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 15))
        try check("01-bienvenue")
        try scrollAndCheck(app.scrollViews.firstMatch, name: "01-bienvenue")
        start.tap()

        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 5))
        try check("02-modeles")
        try scrollAndCheck(app.collectionViews.firstMatch, name: "02-modeles")
        // La liste ne crée une ligne qu'une fois à l'écran : en très grand texte, « Travail » est plus bas.
        let templates = app.collectionViews.firstMatch
        for _ in 0..<4 { templates.swipeDown(velocity: .fast) }
        let work = app.buttons["onboarding.template.work"]
        for _ in 0..<6 where !(work.exists && work.isHittable) {
            templates.swipeUp(velocity: .slow)
        }
        work.tap()

        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        try check("03-note-clavier")
        app.leaveNote()

        XCTAssertTrue(app.buttons["notes.options"].waitForExistence(timeout: 5))
        try check("04-notes")
        app.buttons["notes.options"].tap()
        try check("05-notes-menu", overlaps: false)
        dismissMenu(until: app.buttons["notes.options"])

        app.openNoteFilter()
        XCTAssertTrue(app.buttons["filter.done"].waitForExistence(timeout: 5))
        try check("06-filtre-notes")
        app.buttons["filter.done"].tap()

        tab(0)
        XCTAssertTrue(app.buttons["spaces.options"].waitForExistence(timeout: 5))
        try check("07-dossiers")
        app.buttons["spaces.options"].tap()
        try check("08-dossiers-menu", overlaps: false)
        dismissMenu(until: app.buttons["spaces.options"])

        tab(3)
        try check("09-recherche")

        tab(1)
        openSettings()
        let settings = app.collectionViews["settings"].exists ? app.collectionViews["settings"] : app.collectionViews.firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        try check("10-reglages")
        try scrollAndCheck(settings, name: "10-reglages", pages: 12)

        let discover = app.buttons["settings.plus.discover"]
        // Minglezy Plus est la dernière section.
        for _ in 0..<12 where !(discover.exists && discover.isHittable) {
            settings.swipeUp(velocity: .slow)
        }
        if discover.exists {
            discover.tap()
            // L'offre de l'App Store se charge après l'ouverture de la feuille.
            _ = app.descendants(matching: .any)["plus.features"].waitForExistence(timeout: 20)
            try check("11-plus")
            try scrollAndCheck(app.scrollViews.firstMatch, name: "11-plus")
        }
    }

    /// Liste des tâches, menus, éditeur de tâche, puis calendrier en mois et en semaine.
    private func tasksAndCalendar() throws {
        let demo = ["-reset-data", "-demo-data", "-fake-calendar", "-fake-plus"]
        launch(demo + ["-tasksShowsCalendar", "NO"])
        tab(2)
        let options = app.buttons["tasks.options"]
        XCTAssertTrue(options.waitForExistence(timeout: 10))
        // Les données d'exemple arrivent juste après le lancement.
        _ = app.cells.firstMatch.waitForExistence(timeout: 5)
        try check("20-taches")
        try scrollAndCheck(app.collectionViews.firstMatch, name: "20-taches", pages: 3)

        options.tap()
        try check("21-taches-menu", overlaps: false)
        let presentation = app.buttons["tasks.presentation"]
        if presentation.waitForExistence(timeout: 3) {
            presentation.tap()
            try check("22-taches-presentation", overlaps: false)
        }
        dismissMenu(until: options)

        app.buttons["create.task"].tap()
        let title = app.textFields["task.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Rendre le dossier")
        try check("23-tache-clavier")
        // Le clavier se ferme en faisant glisser la fiche vers le bas, comme dans Rappels.
        let form = app.collectionViews.firstMatch
        form.swipeDown(velocity: .slow)
        if app.keyboards.firstMatch.exists { form.swipeDown(velocity: .slow) }
        try check("24-tache")
        try scrollAndCheck(form, name: "24-tache")

        // Le choix de la vue est retenu : l'app s'ouvre directement en calendrier, sur le mois (D108).
        launch(demo + ["-tasksShowsCalendar", "YES"])
        tab(2)
        let month = app.buttons["calendar.month"]
        XCTAssertTrue(month.waitForExistence(timeout: 10))
        try check("25-calendrier-mois")
        try scrollAndCheck(app.collectionViews.firstMatch, name: "25-calendrier-mois", pages: 2)
        if month.isHittable {
            month.tap()
            try check("26-choix-du-mois", overlaps: false)
        }

        launch(demo + ["-tasksShowsCalendar", "YES", "-calendarStyle", "weekThenMonth"])
        tab(2)
        XCTAssertTrue(app.buttons["calendar.month"].waitForExistence(timeout: 10))
        try check("27-calendrier-semaine")
    }

    // MARK: - Navigation

    /// Les onglets dans l'ordre de l'app : Dossiers, Notes, Tâches, Recherche.
    private func tab(_ index: Int) {
        app.tabBars.buttons.element(boundBy: index).tap()
    }

    /// Ouvre les réglages, dernier élément du menu « … » des notes. En très grand texte, le menu défile et ses
    /// derniers éléments n'existent qu'une fois à l'écran.
    private func openSettings() {
        let menu = app.buttons["notes.options"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let settings = app.buttons["settings.open"]
        for _ in 0..<6 where !(settings.exists && settings.isHittable) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
                .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        }
        settings.tap()
    }

    /// Ferme les menus ouverts en touchant le bord gauche de l'écran (en très grand texte, le menu prend tout le reste),
    /// jusqu'à pouvoir de nouveau toucher `element`. Un sous-menu se ferme d'abord seul.
    private func dismissMenu(until element: XCUIElement) {
        for _ in 0..<3 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5)).tap()
            if element.waitForExistence(timeout: 1), element.isHittable { return }
        }
    }

    /// Fait défiler une liste page par page et contrôle chaque page.
    private func scrollAndCheck(_ list: XCUIElement, name: String, pages: Int = 4) throws {
        guard list.exists else { return }
        for page in 1...pages {
            let before = app.screenshot().pngRepresentation
            list.swipeUp(velocity: .slow)
            if app.screenshot().pngRepresentation == before { break }
            try check("\(name)-\(page + 1)")
        }
    }

    // MARK: - Contrôles

    private func check(_ screen: String, overlaps: Bool = true) throws {
        guard let language = Self.language else { return }
        // Laisse finir les animations d'ouverture.
        _ = app.wait(for: .runningForeground, timeout: 1)
        Thread.sleep(forTimeInterval: 0.6)
        let screenshot = app.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = "\(language.code)-\(size)-\(screen)"
        attachment.lifetime = .keepAlways
        add(attachment)
        if let directory = Self.directory(language: language.code, size: size) {
            try? screenshot.pngRepresentation.write(to: directory.appendingPathComponent("\(screen).png"))
        }

        let window = app.windows.firstMatch.frame
        let (texts, bars) = try visibleTexts(in: window)
        for text in texts where text.frame.minX < window.minX - 1 || text.frame.maxX > window.maxX + 1 {
            note(screen, "sort de l'écran", text)
        }
        if overlaps {
            // Le contenu qui défile passe sous les barres en verre : seuls les textes d'une même couche sont comparés.
            let content = texts.filter { !$0.isInBar && !bars.contains(where: $0.frame.intersects) }
            let layers = [content, texts.filter(\.isInBar)]
            for layer in layers {
                for (index, first) in layer.enumerated() {
                    for second in layer[(index + 1)...] {
                        let overlap = first.frame.intersection(second.frame)
                        if overlap.width > 2, overlap.height > 2, first.label != second.label {
                            note(screen, "chevauche « \(second.label) »", first)
                        }
                    }
                }
            }
        }

        // L'audit d'Apple n'aboutit pas toujours à temps sur un écran chargé : c'est noté, et le parcours continue.
        do {
            try app.performAccessibilityAudit(for: .textClipped) { issue in
                let element = issue.element.map { "« \($0.label) » \(Self.describe($0.frame))" } ?? "élément inconnu"
                self.findings.append("\(screen) | coupé | \(element)")
                return true
            }
        } catch {
            findings.append("\(screen) | audit non terminé | \(error.localizedDescription)")
        }
    }

    private struct Text {
        let label: String
        let frame: CGRect
        /// Dans une barre de navigation, d'onglets ou d'outils.
        let isInBar: Bool
    }

    /// Les textes à l'écran et le cadre des barres, lus d'un coup dans l'arbre d'accessibilité.
    private func visibleTexts(in window: CGRect) throws -> (texts: [Text], bars: [CGRect]) {
        var texts: [Text] = []
        var bars: [CGRect] = []
        let barTypes: Set<XCUIElement.ElementType> = [.navigationBar, .tabBar, .toolbar]
        func visit(_ element: XCUIElementSnapshot, inBar: Bool) {
            let isBar = barTypes.contains(element.elementType)
            if isBar { bars.append(element.frame) }
            if element.elementType == .staticText, !element.label.isEmpty, element.frame.width > 0, element.frame.height > 0,
                element.frame.intersects(window), element.frame.minY >= window.minY, element.frame.maxY <= window.maxY
            {
                texts.append(Text(label: element.label, frame: element.frame, isInBar: inBar))
            }
            for child in element.children { visit(child, inBar: inBar || isBar) }
        }
        visit(try app.snapshot(), inBar: false)
        return (texts, bars)
    }

    private func note(_ screen: String, _ problem: String, _ text: Text) {
        findings.append("\(screen) | \(problem) | « \(text.label) » \(Self.describe(text.frame))")
    }

    private nonisolated static func describe(_ frame: CGRect) -> String {
        "(\(Int(frame.minX)), \(Int(frame.minY)), \(Int(frame.width)) × \(Int(frame.height)))"
    }

    private static func directory(language: String, size: String) -> URL? {
        guard let root = ProcessInfo.processInfo.environment["LAYOUT_DIR"] else { return nil }
        let directory = URL(fileURLWithPath: root).appendingPathComponent(language).appendingPathComponent(size)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}

// MARK: - Une classe par langue

final class LayoutAuditEnglish: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("en", "en_US") }
}

final class LayoutAuditBritishEnglish: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("en-GB", "en_GB") }
}

final class LayoutAuditFrench: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("fr", "fr_FR") }
}

final class LayoutAuditGerman: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("de", "de_DE") }
}

final class LayoutAuditSpanish: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("es", "es_ES") }
}

final class LayoutAuditLatinAmericanSpanish: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("es-419", "es_MX") }
}

final class LayoutAuditItalian: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("it", "it_IT") }
}

final class LayoutAuditBrazilianPortuguese: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("pt-BR", "pt_BR") }
}

final class LayoutAuditEuropeanPortuguese: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("pt-PT", "pt_PT") }
}

final class LayoutAuditRussian: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("ru", "ru_RU") }
}

final class LayoutAuditJapanese: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("ja", "ja_JP") }
}

final class LayoutAuditKorean: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("ko", "ko_KR") }
}

final class LayoutAuditSimplifiedChinese: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("zh-Hans", "zh_CN") }
}

final class LayoutAuditTraditionalChinese: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("zh-Hant", "zh_TW") }
}

final class LayoutAuditHindi: LayoutAuditTests {
    override class var language: (code: String, locale: String)? { ("hi", "hi_IN") }
}
