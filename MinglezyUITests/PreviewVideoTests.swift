import XCTest

/// Joue les deux parcours des vidéos d'aperçu de la fiche App Store, **en anglais américain** (D166).
///
/// Ces tests ne vérifient presque rien : ils conduisent l'app comme le ferait une personne, avec des pauses pour que l'on suive,
/// pendant que `Scripts/record_preview.sh` filme le simulateur. Chaque test écrit dans `PREVIEW_DIR` la liste des moments où une
/// légende ou un badge change (`<nom>.json`), que `Scripts/make_preview.py` lit pour monter la vidéo finale.
///
/// L'app est lancée avec `-show-touches` (D166) : chaque appui est montré par un rond.
@MainActor
final class PreviewVideoTests: XCTestCase {
    private var events: [[String: Any]] = []

    override func setUp() async throws {
        continueAfterFailure = false
        events = []
    }

    // MARK: - Outils

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments =
            ["-reset-data", "-demo-data", "-demo-english", "-demo-photos", "-show-touches", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
            + extra
        app.launch()
        return app
    }

    /// Les notes en galerie, comme dans la fiche : le choix se fait avant le début du film, et l'app le retient (D108).
    private func showGallery(_ app: XCUIApplication) {
        app.buttons["notes.options"].tap()
        let gallery = app.buttons["Gallery"]
        XCTAssertTrue(gallery.waitForExistence(timeout: 5))
        gallery.tap()
        pause(2)  // le temps de charger les vignettes
    }

    private func mark(_ kind: String, _ text: String = "") {
        events.append(["t": Date().timeIntervalSince1970, "kind": kind, "text": text])
    }

    /// Un repère sans effet sur le film, pour mesurer où le temps passe quand on règle les pauses.
    private func step(_ label: String) {
        mark("step", label)
    }

    /// Passe en accéléré (facteur 2, 3…) jusqu'au prochain appel : pour les attentes qui n'ont rien à montrer. 1 revient à la normale.
    private func speed(_ factor: Double) {
        mark("speed", String(factor))
    }

    /// Une légende à l'écran jusqu'à la suivante. Une fonction réservée aux abonnés le dit par un badge sans nom de marque.
    /// Les règles d'Apple pour les aperçus : pas de promotion de la marque, pas de mot sur le temps (« en un instant »).
    private func caption(_ text: String, subscription: Bool = false) {
        mark("caption", text)
        mark("badge", subscription ? "Subscription feature" : "")
    }

    private func finish(_ name: String) {
        mark("end")
        guard let directory = ProcessInfo.processInfo.environment["PREVIEW_DIR"] else { return }
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        if let data = try? JSONSerialization.data(withJSONObject: events, options: [.prettyPrinted]) {
            try? data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name).json"))
        }
    }

    private func pause(_ seconds: TimeInterval) {
        _ = XCTWaiter().wait(for: [XCTestExpectation(description: "pause")], timeout: seconds)
    }

    /// Les attentes de XCUITest (chercher un élément, laisser finir une animation) n'ont rien à montrer : elles passent en accéléré,
    /// et l'appui lui-même, avec son rond, reste à vitesse normale.
    private func tap(_ element: XCUIElement) {
        speed(4)
        element.tap()
        speed(1)
    }

    private func wait(_ element: XCUIElement, _ timeout: TimeInterval = 8) {
        speed(4)
        XCTAssertTrue(element.waitForExistence(timeout: timeout))
        speed(1)
    }

    /// Tape un texte mot par mot, en accéléré, pour qu'on le voie venir sans attendre une lettre à la fois.
    private func type(_ text: String, into element: XCUIElement, fast: Double = 2) {
        speed(fast)
        let words = text.split(separator: " ", omittingEmptySubsequences: false)
        for (index, word) in words.enumerated() {
            element.typeText(index < words.count - 1 ? "\(word) " : String(word))
        }
        speed(1)
    }

    // MARK: - Vidéo A : écrire, agir, planifier, retrouver, ranger

    func testPreviewWriteItFindIt() {
        let app = launch(["-fake-plus-off", "-fake-calendar"])
        XCTAssertTrue(app.staticTexts["Weekend ideas"].waitForExistence(timeout: 10))
        showGallery(app)
        mark("start")
        caption("Write your notes")
        pause(1.6)  // la galerie reste visible un moment avant le premier appui

        // 1. Une note neuve, le clavier est déjà là.
        tap(app.buttons["New Note"])
        let title = app.textFields["note.title"]
        wait(title)
        tap(title)
        type("Packing list", into: title, fast: 1)
        let body = app.textViews["note.body"]
        tap(body)
        type("Don't forget\n", into: body)

        // 2. Des cases à cocher, puis les tâches d'un geste.
        caption("Turn ideas into tasks")
        tap(app.buttons["toolbar.checkbox"])
        type("Buy train tickets\nCall Anna about dinner\nCharge the camera", into: body, fast: 3)
        speed(4)
        app.leaveNote()
        let accept = app.buttons["suggestion.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 6))
        speed(1)
        pause(0.5)
        tap(accept)
        pause(0.4)

        // 3. Les tâches et le calendrier, avec les événements.
        caption("Plan your days")
        tap(app.tabBars.buttons["Tasks"])
        pause(0.8)
        app.showTasks(asCalendar: true)
        let show = app.buttons["calendar.events.show"]
        wait(show)
        tap(show)
        speed(3)
        _ = app.staticTexts["Team meeting"].waitForExistence(timeout: 5)
        speed(1)
        pause(1.2)

        // 4. La recherche.
        caption("Search notes and tasks")
        tap(app.tabBars.buttons["Search"])
        let field = app.searchFields.firstMatch
        wait(field)
        tap(field)
        type("plan", into: field, fast: 1)
        speed(3)
        XCTAssertTrue(app.staticTexts["Chapter 3 plan"].firstMatch.waitForExistence(timeout: 5))
        field.typeText("\n")
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
        speed(1)
        pause(1.2)

        // 5. Un dossier : les tâches en haut, les notes dessous.
        caption("Organize with folders")
        tap(app.tabBars.buttons["Folders"])
        let folder = app.staticTexts["Lisbon trip"]
        wait(folder)
        pause(0.4)
        tap(folder)
        speed(3)
        XCTAssertTrue(app.staticTexts["Lisbon itinerary"].firstMatch.waitForExistence(timeout: 5))
        speed(1)
        pause(1.4)
        finish("preview-a")
    }

    // MARK: - Vidéo B : pièces jointes, calculs, verrou

    func testPreviewMakeItYours() {
        let app = launch(["-fake-plus", "-demo-attachments", "-demo-no-video"])
        XCTAssertTrue(app.staticTexts["Weekend ideas"].waitForExistence(timeout: 10))
        showGallery(app)
        mark("start")

        // La transcription d'un son n'y est pas : elle passait par un faux moteur de parole (`-fake-transcriber`), dont le texte n'est pas
        // celui qu'un vrai iPhone écrirait. Apple veut des images de l'app telle qu'elle est (D166).

        // 1. La galerie, puis une note avec une photo, une vidéo, un PDF, un lieu et un lien.
        caption("Add photos, PDFs, places and more")
        pause(1.4)
        let attachments = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Attachments")).firstMatch
        wait(attachments, 10)
        tap(attachments)
        wait(app.textViews["note.body"], 10)
        pause(1.2)
        // On fait défiler pour montrer les autres pièces jointes, puis on remonte : la carte du son doit rester à portée du doigt.
        app.swipeUp(velocity: .slow)
        pause(0.8)
        app.swipeDown(velocity: .slow)
        pause(0.4)

        app.leaveNote()

        // 3. Calculer et tracer dans une note.
        caption("Calculate and graph in your notes", subscription: true)
        tap(app.buttons["New Note"])
        let title = app.textFields["note.title"]
        wait(title)
        tap(title)
        type("Monthly budget", into: title, fast: 2)
        let body = app.textViews["note.body"]
        tap(body)
        speed(3)
        body.typeText("rent = 850\nrent × 12 =\ngroceries = 320\n1500 - rent - groceries =\n2x + 3 = 11 ?\n")
        speed(1)
        pause(0.8)
        tap(app.buttons["note.menu.attach"])
        tap(app.buttons["Graph"])
        let function = app.textFields["graph.function"]
        wait(function)
        tap(function)
        speed(2)
        function.typeText("f(x) = sin(x)")
        wait(app.descendants(matching: .any)["graph.preview"])
        speed(1)
        tap(app.buttons["graph.done"])
        wait(app.descendants(matching: .any)["note.attachment.graph"], 10)
        let dismiss = app.buttons["toolbar.dismiss"]
        if dismiss.exists { tap(dismiss) }
        pause(1.6)
        app.leaveNote()

        // 4. Verrouiller une note.
        caption("Lock your private notes", subscription: true)
        let weekend = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Weekend ideas")).firstMatch
        wait(weekend)
        tap(weekend)
        wait(app.textViews["note.body"])
        tap(app.buttons["More Actions"])
        tap(app.buttons["note.menu.lock"])
        let password = app.secureTextFields["lock.password"]
        wait(password)
        tap(password)
        speed(2)
        password.typeText("motdepasse1")
        speed(1)
        let confirmation = app.secureTextFields["lock.confirmation"]
        tap(confirmation)
        speed(2)
        confirmation.typeText("motdepasse1")
        speed(1)
        tap(app.buttons["lock.submit"])
        // Sans Face ID simulé, le simulateur n'en propose pas : on ne montre que ce que l'app fait vraiment.
        let use = app.alerts.buttons["Use Face ID"].firstMatch
        if use.waitForExistence(timeout: 3) { tap(use) }
        wait(app.textViews["note.body"])
        tap(app.buttons["More Actions"])
        tap(app.buttons["note.menu.lockNow"])
        wait(app.staticTexts["This note is locked."])
        pause(1.4)
        finish("preview-b")
    }

    // MARK: - Short YouTube : une prise pour tous les plans filmés

    /// Le Short vertical de présentation (`docs/video/short/script.md`). Chaque plan filmé commence par un repère « scene »
    /// que `Scripts/short/short4k.swift` lit pour découper la prise. Les attentes sans intérêt sont raccourcies au montage.
    func testShortPresentation() {
        let app = launch(["-fake-plus", "-fake-calendar", "-demo-attachments", "-demo-no-video"])
        XCTAssertTrue(app.staticTexts["Weekend ideas"].waitForExistence(timeout: 10))
        // Avant le film : les tâches en calendrier avec les événements, pour que le plan 5 les montre dès l'onglet ouvert
        // (l'app retient ces choix).
        app.tabBars.buttons["Tasks"].tap()
        app.showTasks(asCalendar: true)
        let show = app.buttons["calendar.events.show"]
        XCTAssertTrue(show.waitForExistence(timeout: 8))
        show.tap()
        _ = app.staticTexts["Team meeting"].waitForExistence(timeout: 5)
        // La semaine seule : le plan 5 déplie le mois à l'écran. L'app retient ce choix d'un lancement à l'autre.
        let expand = app.buttons["calendar.expand"]
        if expand.waitForExistence(timeout: 3), expand.label.localizedCaseInsensitiveContains("week") { expand.tap() }
        app.tabBars.buttons["Notes"].tap()
        showGallery(app)
        mark("start")
        pause(1)

        // Plan 3. Écrire tout de suite.
        mark("scene", "write")
        pause(0.6)
        tap(app.buttons["New Note"])
        let title = app.textFields["note.title"]
        wait(title)
        tap(title)
        type("Packing list", into: title, fast: 1)
        let body = app.textViews["note.body"]
        tap(body)
        type("Don't forget\n", into: body, fast: 1)
        pause(0.4)

        // Plan 4. Des cases à cocher, puis les tâches d'un geste.
        mark("scene", "tasks")
        tap(app.buttons["toolbar.checkbox"])
        type("Buy train tickets\nCall Anna about dinner\nCharge the camera", into: body, fast: 3)
        speed(4)
        app.leaveNote()
        let accept = app.buttons["suggestion.accept"]
        XCTAssertTrue(accept.waitForExistence(timeout: 6))
        speed(1)
        pause(0.5)
        tap(accept)
        pause(0.8)

        // Plan 5. Les tâches et les événements dans le calendrier, préparés avant le film.
        mark("scene", "calendar")
        tap(app.tabBars.buttons["Tasks"])
        wait(app.staticTexts["Team meeting"])
        pause(0.3)
        // Deux gestes pour que le plan vive : le mois se déplie, puis une tâche du jour est cochée (« Call the dentist »,
        // la deuxième du jour).
        tap(app.buttons["calendar.expand"])
        pause(0.5)
        let complete = app.buttons.matching(identifier: "task.complete").element(boundBy: 1)
        wait(complete)
        tap(complete)
        pause(1.2)

        // Plan 6. Une note avec ses pièces jointes.
        mark("scene", "attachments")
        tap(app.tabBars.buttons["Notes"])
        let attachments = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Attachments")).firstMatch
        wait(attachments, 10)
        if !attachments.isHittable { app.swipeUp(velocity: .slow) }
        tap(attachments)
        let note = app.textViews["note.body"]
        wait(note, 10)
        pause(0.6)
        // Un court défilement, jusqu'à la carte du lieu : plus bas, le dessin de démo n'a pas sa place dans le Short
        // (retour de Jeff).
        let from = note.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -220)), withVelocity: .slow,
                   thenHoldForDuration: 0.1)
        pause(1)

        // Plan 7. La recherche.
        mark("scene", "search")
        speed(4)
        app.leaveNote()
        speed(1)
        tap(app.tabBars.buttons["Search"])
        let field = app.searchFields.firstMatch
        wait(field)
        tap(field)
        type("plan", into: field, fast: 1)
        speed(3)
        XCTAssertTrue(app.staticTexts["Chapter 3 plan"].firstMatch.waitForExistence(timeout: 5))
        field.typeText("\n")
        _ = app.keyboards.firstMatch.waitForNonExistence(timeout: 5)
        speed(1)
        pause(1.2)

        // Plan 9. Un dossier, les tâches en haut et les notes dessous.
        mark("scene", "folders")
        tap(app.tabBars.buttons["Folders"])
        let folder = app.staticTexts["Lisbon trip"]
        wait(folder)
        pause(0.4)
        tap(folder)
        speed(3)
        XCTAssertTrue(app.staticTexts["Lisbon itinerary"].firstMatch.waitForExistence(timeout: 5))
        speed(1)
        pause(1.4)

        shortCalculate(app)
        finish("short")
    }

    /// Plan 10 du Short. Calculer dans une note (Minglezy Plus) : un résultat et une équation, que l'app écrit en vert.
    /// Pas de graphique, trop long à créer pour les quatre secondes du plan.
    private func shortCalculate(_ app: XCUIApplication) {
        mark("scene", "calculate")
        tap(app.tabBars.buttons["Notes"])
        tap(app.buttons["New Note"])
        let budget = app.textFields["note.title"]
        wait(budget)
        tap(budget)
        type("Budget", into: budget, fast: 2)
        let sheet = app.textViews["note.body"]
        tap(sheet)
        sheet.typeText("rent = 850\nrent × 12 =\n2x + 3 = 11 ?\n")
        // Le clavier se range pour laisser voir les résultats.
        let dismiss = app.buttons["toolbar.dismiss"]
        if dismiss.exists { tap(dismiss) }
        pause(1.6)
    }
}
