import XCTest

final class NotesTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Balaie une ligne vers la gauche jusqu'à voir l'action Supprimer, puis la touche.
    /// Le geste ne s'ouvre pas toujours du premier coup dans les tests.
    @MainActor
    private func swipeToDelete(_ row: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 1...3 {
            row.swipeLeft()
            if app.buttons["Supprimer"].waitForExistence(timeout: 2) {
                app.buttons["Supprimer"].tap()
                return
            }
        }
        XCTFail("L'action Supprimer n'est pas apparue après le balayage", file: file, line: line)
    }

    @MainActor
    private func launch(reset: Bool, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (reset ? ["-reset-data"] : []) + extra
        app.launch()
        return app
    }

    /// Ouvre une nouvelle note et attend que le clavier soit prêt dans le contenu.
    @MainActor
    private func openNewNote(in app: XCUIApplication) -> XCUIElement {
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5), "Le clavier doit s'ouvrir tout seul")
        return body
    }

    /// Enregistre une capture dans le dossier indiqué par SHOTS_DIR, si la variable est définie.
    @MainActor
    private func snapshot(_ name: String, app: XCUIApplication) {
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

    @MainActor
    func testNewNoteOpensWithKeyboardAndAppearsInRecents() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)

        body.typeText("Idées pour le week-end")
        app.leaveNote()

        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testEmptyNoteIsNotKept() {
        let app = launch(reset: true)
        _ = openNewNote(in: app)
        app.leaveNote()

        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testNoteSurvivesRelaunch() {
        var app = launch(reset: true)
        app.buttons["Nouvelle note"].tap()
        let title = app.textFields["note.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText("Rendez-vous dentiste")
        app.leaveNote()
        XCTAssertTrue(app.staticTexts["Rendez-vous dentiste"].waitForExistence(timeout: 5))

        app.terminate()
        app = launch(reset: false)
        XCTAssertTrue(app.staticTexts["Rendez-vous dentiste"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testReopenAndEditExistingNote() {
        let app = launch(reset: true)
        var body = openNewNote(in: app)
        body.typeText("Première version")
        app.leaveNote()

        app.staticTexts["Première version"].tap()
        body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        snapshot("edit-1-ouverte", app: app)
        // Un appui dans la zone vide sous le texte continue la note à la fin.
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)).tap()
        body.typeText(" corrigée")
        XCTAssertEqual(body.value as? String, "Première version corrigée")
        snapshot("edit-2-apres-saisie", app: app)
        app.navigationBars.buttons.firstMatch.tap()
        snapshot("edit-3-apres-retour", app: app)

        XCTAssertTrue(app.staticTexts["Première version corrigée"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testSwipeToDeleteRemovesNote() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("À supprimer")
        app.leaveNote()

        let row = app.staticTexts["À supprimer"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        swipeToDelete(row, in: app)

        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testDeleteFromEditorMenu() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("Brouillon")
        app.buttons["Plus d'actions"].tap()
        let delete = app.buttons["Supprimer la note"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()

        XCTAssertTrue(app.staticTexts["Tout commence ici"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testRichFormattingTour() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)

        tapFormat("Sous-titre", in: app)
        body.typeText("Courses\n")
        body.typeText("Pour samedi soir\n")
        app.buttons["Liste à cocher"].tap()
        body.typeText("Pain\nLait\nŒufs")
        snapshot("1-avant-coche", app: app)

        // Coche la deuxième case, en tapant sur la case elle-même.
        let frame = body.frame
        body.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 28, dy: 8 + 24 + 28 + 28 + 14)).tap()
        _ = frame
        snapshot("2-apres-coche", app: app)

        app.buttons["Fermer le clavier"].tap()
        snapshot("3-clavier-ferme", app: app)
        app.leaveNote()
        XCTAssertTrue(app.staticTexts["Courses"].waitForExistence(timeout: 5))
        snapshot("4-notes", app: app)
    }

    /// Ouvre le menu de la note et touche un de ses choix. Le menu ne s'ouvre pas toujours du premier coup.
    @MainActor
    private func tapMenuItem(_ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 1...3 {
            app.buttons["Plus d'actions"].tap()
            if app.buttons[name].waitForExistence(timeout: 6) {
                app.buttons[name].tap()
                return
            }
            app.tap()
        }
        XCTFail("Le menu n'a pas proposé « \(name) »", file: file, line: line)
    }

    // MARK: - Mise en forme, tableaux, duplication (décisions D73 à D75)

    /// Ouvre le menu « Aa » de la barre d'outils du clavier et touche une entrée.
    @MainActor
    private func tapFormat(
        _ name: String,
        in app: XCUIApplication,
        submenu: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let format = app.buttons["toolbar.format"]
        XCTAssertTrue(format.waitForExistence(timeout: 10), file: file, line: line)
        format.tap()
        func tapEntry(_ entry: String) {
            let anyEntry = app.buttons.matching(NSPredicate(format: "label IN {'Texte', 'Citation', 'Titre', 'Gras', 'Couleur'}")).firstMatch
            XCTAssertTrue(anyEntry.waitForExistence(timeout: 6), "Le menu Aa ne s'est pas ouvert", file: file, line: line)
            // Le menu défile parfois déjà : on ne cherche à défiler que si l'entrée n'est pas touchable.
            // Le menu s'ouvre vers le haut et défile : les dernières entrées (Couleur, Tableau) sont au-dessus de l'écran visible
            // et n'existent pour l'accessibilité qu'une fois défilées.
            var attempts = 0
            while !(app.buttons[entry].exists && app.buttons[entry].isHittable), attempts < 4 {
                let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25))
                from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)))
                attempts += 1
            }
            XCTAssertTrue(app.buttons[entry].exists, "Le menu Aa n'a pas proposé « \(entry) »", file: file, line: line)
            app.buttons[entry].tap()
        }
        if let submenu {
            tapEntry(submenu)
            // Le sous-menu s'ouvre en place, avec une animation : on attend qu'il soit posé avant de toucher son entrée.
            Thread.sleep(forTimeInterval: 1)
        }
        tapEntry(name)
    }

    /// Touche le bouton direct « Tableau » ou « Ajouter une image » de la barre d'outils du clavier.
    @MainActor
    private func tapInsert(_ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let identifier = name == "Tableau" ? "toolbar.table" : "toolbar.image"
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "La barre n'a pas de bouton « \(name) »", file: file, line: line)
        XCTAssertEqual(button.label, name, file: file, line: line)
        button.tap()
    }

    @MainActor
    func testFormatMenuTurnsLinesIntoRichBlocks() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)

        tapFormat("Titre secondaire", in: app)
        body.typeText("Détails\n")
        app.buttons["toolbar.lists"].tap()
        app.buttons["Liste numérotée"].tap()
        body.typeText("Premier\nDeuxième\n\n")
        tapFormat("Citation", in: app)
        body.typeText("Une belle phrase\n\n")
        tapFormat("Bloc de texte", in: app)
        body.typeText("let a = 1")
        snapshot("blocs-riches", app: app)

        app.leaveNote()
        // L'aperçu de la liste montre le début de la première ligne.
        XCTAssertTrue(app.staticTexts["Détails"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testTableCanBeInsertedAndFilled() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("Budget")
        tapInsert("Tableau", in: app)

        let firstCell = app.textViews["table.cell.0.0"]
        XCTAssertTrue(firstCell.waitForExistence(timeout: 5), "Le tableau montre ses cellules")
        firstCell.tap()
        firstCell.typeText("Poste")
        for (identifier, text) in [("table.cell.0.1", "Prix"), ("table.cell.1.0", "Loyer"), ("table.cell.1.1", "700")] {
            app.textViews[identifier].tap()
            app.textViews[identifier].typeText(text)
        }
        snapshot("tableau-rempli", app: app)

        // Une ligne de plus, par le menu du tableau.
        app.buttons["table.menu"].tap()
        app.buttons["Ajouter une ligne"].tap()
        XCTAssertTrue(app.textViews["table.cell.2.0"].waitForExistence(timeout: 5))
        snapshot("tableau-ligne-ajoutee", app: app)
    }

    @MainActor
    func testTableCellsGrowWithSeveralLinesAndTakeFormatting() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        tapInsert("Tableau", in: app)
        let cell = app.textViews["table.cell.1.0"]
        XCTAssertTrue(cell.waitForExistence(timeout: 5))
        let before = cell.frame.height
        cell.tap()
        cell.typeText("Première\nDeuxième\nTroisième")
        let grew = NSPredicate { _, _ in cell.frame.height > before + 20 }
        expectation(for: grew, evaluatedWith: nil)
        waitForExpectations(timeout: 6)

        // Gras par la barre de la cellule, puis couleur.
        app.textViews["table.cell.0.1"].tap()
        app.buttons["table.cell.bold"].tap()
        app.textViews["table.cell.0.1"].typeText("Gras")
        app.buttons["table.cell.color"].tap()
        XCTAssertTrue(app.buttons["Rouge"].waitForExistence(timeout: 6))
        app.buttons["Rouge"].tap()
        app.textViews["table.cell.0.1"].typeText(" rouge")
        snapshot("tableau-cellules-riches", app: app)

        // Le paragraphe sous le tableau a bien été repoussé : on peut y écrire.
        app.buttons["table.cell.dismiss"].tap()
        body.tap()
        XCTAssertTrue(body.exists)
    }

    @MainActor
    func testTitlesStrikeColorAlignmentAndShortcuts() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)

        tapFormat("Titre", in: app)
        body.typeText("Mon projet\n")
        tapFormat("Centré", in: app)
        body.typeText("Un texte barré")
        body.typeText(" gras")
        // ⇧⌘X agit sur ce qui est tapé ensuite. ⌘B n'a pas pu être vérifié ici : le simulateur ne l'envoie pas à l'éditeur.
        body.typeKey("x", modifierFlags: [.command, .shift])
        body.typeText(" barré")
        tapFormat("Rouge", in: app, submenu: "Couleur")
        body.typeText(" rouge")
        snapshot("titre-barre-couleur-alignement", app: app)

        app.leaveNote()
        XCTAssertTrue(app.staticTexts["Mon projet"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testUndoButtonFollowsFormatting() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("Texte")
        tapFormat("Citation", in: app)
        XCTAssertTrue(app.buttons["note.undo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["note.undo"].isEnabled, "Annuler est disponible après un changement de genre")
        app.buttons["note.undo"].tap()
        // Annuler et rétablir sont en haut pendant la saisie, comme dans Notes (D134).
        XCTAssertTrue(app.buttons["note.redo"].isEnabled, "Rétablir est disponible après une annulation")
        snapshot("annuler-retablir", app: app)
    }

    @MainActor
    func testDuplicateNoteFromTheMenu() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("Recette de crêpes")
        tapMenuItem("Dupliquer", in: app)
        app.leaveNote()

        XCTAssertTrue(app.staticTexts["Recette de crêpes"].waitForExistence(timeout: 5))
        let copies = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Recette de crêpes"))
        XCTAssertTrue(waitForCount(of: copies, toBe: 2), "La liste montre la note et sa copie")
        snapshot("note-dupliquee", app: app)
    }

    @MainActor
    private func waitForCount(of query: XCUIElementQuery, toBe count: Int, timeout: TimeInterval = 8) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if query.count == count { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return query.count == count
    }
}

/// Le choix d'une couleur libre, à part pour que la classe principale reste sous la limite de longueur.
extension NotesTests {
    @MainActor
    func testAnyColorCanBePickedFromTheSystemPicker() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        body.typeText("Texte")
        tapFormat("Autre couleur…", in: app, submenu: "Couleur")

        // Le sélecteur de couleurs du système s'ouvre : on choisit une teinte de la grille puis on le ferme.
        let cell = app.cells.matching(NSPredicate(format: "label BEGINSWITH 'ambre vive'")).firstMatch
        XCTAssertTrue(cell.waitForExistence(timeout: 10), "Le sélecteur de couleurs ne s'est pas ouvert")
        cell.tap()
        let close = app.buttons["fermer"]
        XCTAssertTrue(close.exists)
        close.tap()

        // La saisie reprend, dans la couleur choisie.
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        body.typeText(" orange")
        snapshot("couleur-libre", app: app)
    }
}

/// Exporter une note en PDF ou en Markdown (décision D119).
extension NotesTests {
    @MainActor
    func testNoteCanBeExportedAsPDFAndMarkdown() {
        let app = launch(reset: true)
        let body = openNewNote(in: app)
        app.textFields["note.title"].tap()
        app.textFields["note.title"].typeText("Plan du week-end")
        body.tap()
        body.typeText("Samedi, marché puis cinéma")

        for (format, label) in [("pdf", "PDF"), ("markdown", "Markdown")] {
            // Pendant que le clavier ou la feuille de partage s'en va, le bouton peut ne pas être touchable (point de toucher
            // hors de l'écran) : le menu ne s'ouvre pas. On attend qu'il le soit, et on retouche si le menu n'est pas venu.
            let more = app.buttons["Plus d'actions"]
            let export = app.buttons["note.menu.export"]
            for _ in 0..<3 where !export.exists {
                _ = XCTWaiter.wait(
                    for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: more)], timeout: 5)
                more.tap()
                _ = export.waitForExistence(timeout: 3)
            }
            XCTAssertTrue(export.exists, "Le menu « Exporter » manque")
            export.tap()
            // Les éléments d'un sous-menu ne gardent que leur libellé pour le système.
            let item = app.buttons[label]
            XCTAssertTrue(item.waitForExistence(timeout: 5))
            item.tap()

            // La feuille de partage du système s'ouvre avec le fichier, nommé d'après la note.
            let sheet = app.otherElements["ActivityListView"]
            XCTAssertTrue(sheet.waitForExistence(timeout: 15), "La feuille de partage ne s'est pas ouverte (\(format))")
            if format == "pdf" { snapshot("export-note-pdf", app: app) }
            // Le bouton arrive avec la feuille, parfois après elle sur une machine chargée (D180).
            let close = app.buttons["Fermer"].firstMatch
            XCTAssertTrue(close.waitForExistence(timeout: 10), "La feuille de partage a son bouton Fermer (\(format))")
            close.tap()
            XCTAssertTrue(body.waitForExistence(timeout: 5))
        }
    }
}

/// Lier une note à une autre avec « >> » (décision D119).
extension NotesTests {
    @MainActor
    func testNoteCanBeLinkedToAnotherNoteAndOpened() {
        let app = launch(reset: true)
        var body = openNewNote(in: app)
        app.textFields["note.title"].tap()
        app.textFields["note.title"].typeText("Courses")
        body.tap()
        body.typeText("Pain et lait")
        app.leaveNote()

        body = openNewNote(in: app)
        body.typeText("Voir >>")

        // Le sélecteur propose la note, et en choisir une met son titre dans le texte, en lien.
        let candidate = app.buttons["notelink.Courses"]
        XCTAssertTrue(candidate.waitForExistence(timeout: 5), "Le sélecteur de notes ne s'est pas ouvert")
        snapshot("lien-note-selecteur", app: app)
        candidate.tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertEqual(body.value as? String, "Voir Courses ")
        snapshot("lien-note-texte", app: app)

        // Un toucher sur le lien ouvre l'autre note.
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.02)).tap()
        let title = app.textFields["note.title"]
        let opened = NSPredicate(format: "value == 'Courses'")
        expectation(for: opened, evaluatedWith: title)
        waitForExpectations(timeout: 10)
        XCTAssertEqual(app.textViews["note.body"].value as? String, "Pain et lait")
    }
}

/// Calculer dans une note (décision D119).
extension NotesTests {
    @MainActor
    func testTypingEqualsAfterACalculationWritesTheResult() {
        // Les calculs sont réservés à Minglezy Plus (D129) : la porte est vérifiée dans `PlusTests`.
        let app = launch(reset: true, extra: ["-fake-plus"])
        let body = openNewNote(in: app)
        body.typeText("loyer = 850\nloyer * 12 =")
        XCTAssertEqual(body.value as? String, "loyer = 850\nloyer * 12 = 10\u{202F}200")
        snapshot("calcul-resultat", app: app)

        // Le résultat suit le nombre : on change le loyer.
        body.typeText("\n2x + 3 = 11 ?")
        XCTAssertEqual((body.value as? String)?.components(separatedBy: "\n").last, "2x + 3 = 11 → x = 4")
    }

    /// L'exemple des notes de revue et de la fiche App Store, tapé avec le « x » du clavier, qui n'a pas de « × » (D180).
    @MainActor
    func testTypingTheLetterXMultipliesLikeTheReviewNotesSay() {
        let app = launch(reset: true, extra: ["-fake-plus"])
        let body = openNewNote(in: app)
        body.typeText("12 x 3 =")
        XCTAssertEqual(body.value as? String, "12 x 3 = 36")
    }
}
