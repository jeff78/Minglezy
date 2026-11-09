import XCTest

/// Joindre des photos, des vidéos, des fichiers, des sons, des liens et des lieux à une note (décision D84).
/// La note d'exemple (`-demo-attachments`) porte une vidéo, un son, un PDF, un fichier texte, un lien et un lieu.
final class AttachmentsTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func openDemoNote(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-attachments"] + extraArguments
        app.launch()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pièces jointes")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "La note d'exemple doit arriver")
        row.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        return app
    }

    @MainActor
    func snapshot(_ name: String, _ app: XCUIApplication) {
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
    func testEachKindOfAttachmentIsShownAsACard() {
        let app = openDemoNote()
        for kind in ["video", "audio", "file"] {
            XCTAssertTrue(
                app.descendants(matching: .any)["note.attachment.\(kind)"].waitForExistence(timeout: 10),
                "La carte « \(kind) » doit être affichée"
            )
        }
        snapshot("pieces-jointes-haut", app)
        app.swipeUp()
        for kind in ["link", "place"] {
            XCTAssertTrue(
                app.descendants(matching: .any)["note.attachment.\(kind)"].waitForExistence(timeout: 10),
                "La carte « \(kind) » doit être affichée"
            )
        }
        snapshot("pieces-jointes-bas", app)
    }

    @MainActor
    func testTheAttachMenuOffersEverything() {
        let app = openDemoNote()
        app.buttons["note.menu.attach"].tap()
        for title in ["Photothèque", "Joindre un fichier", "Insérer un PDF", "Enregistrer un son", "Ajouter un lien", "Ajouter un lieu"] {
            XCTAssertTrue(app.buttons[title].waitForExistence(timeout: 5), "Le menu doit proposer « \(title) »")
        }
        snapshot("menu-trombone", app)
    }

    @MainActor
    func testAddingALinkInsertsACard() {
        let app = openDemoNote()
        app.buttons["note.menu.attach"].tap()
        app.buttons["Ajouter un lien"].tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("pas une adresse")
        app.alerts.buttons["Ajouter"].tap()
        XCTAssertTrue(app.alerts["Cette adresse n'est pas valide"].waitForExistence(timeout: 5), "Une adresse fausse doit être refusée")
        app.alerts.buttons["OK"].tap()

        app.buttons["note.menu.attach"].tap()
        app.buttons["Ajouter un lien"].tap()
        let second = app.alerts.textFields.firstMatch
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        second.typeText("exemple.fr")
        app.alerts.buttons["Ajouter"].tap()
        let cards = app.descendants(matching: .any).matching(identifier: "note.attachment.link")
        // Le lien de la note d'exemple, plus celui qu'on vient d'ajouter.
        let expectation = NSPredicate(format: "count == 2")
        wait(for: [XCTNSPredicateExpectation(predicate: expectation, object: cards)], timeout: 15)
    }

    @MainActor
    func testTheRecorderAsksForNothingBeforeRecording() {
        let app = openDemoNote()
        app.buttons["note.menu.attach"].tap()
        app.buttons["Enregistrer un son"].tap()
        XCTAssertTrue(app.buttons["recorder.record"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["recorder.add"].isEnabled, "Rien à ajouter avant d'avoir enregistré")
        snapshot("enregistreur", app)
        app.buttons["recorder.cancel"].tap()
    }

    @MainActor
    func testThePlacePickerOffersTheCurrentPositionAndSearch() {
        let app = openDemoNote()
        app.buttons["note.menu.attach"].tap()
        app.buttons["Ajouter un lieu"].tap()
        XCTAssertTrue(app.buttons["place.current"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.searchFields.firstMatch.exists)
        snapshot("choix-du-lieu", app)
    }

    @MainActor
    func testTouchingAPDFOpensItForAnnotation() {
        let app = openDemoNote()
        let card = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "note.attachment.file", "Contrat de location")
        ).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), "La carte du PDF doit être affichée")
        card.tap()
        // L'aperçu du système montre le document, avec le bouton du Markup (annoter) dans sa barre du bas.
        XCTAssertTrue(app.buttons["pdf.done"].waitForExistence(timeout: 15), "L'aperçu du PDF doit s'ouvrir avec son bouton Terminé")
        snapshot("pdf-annoter", app)
        // Rien n'a été annoté : fermer ne touche pas à la note, et la carte garde le même PDF.
        app.buttons["pdf.done"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        XCTAssertTrue(card.exists)
        XCTAssertEqual(card.label, "Contrat de location.pdf, PDF · 2 pages · 5 ko")
    }

    @MainActor
    func testDeletingACardFromItsMenu() {
        let app = openDemoNote()
        let cards = app.descendants(matching: .any).matching(identifier: "note.attachment.file")
        let card = cards.firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let before = cards.count
        card.press(forDuration: 1.0)
        let delete = app.buttons["Supprimer"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "Le menu de la carte doit proposer Supprimer")
        delete.tap()
        let expectation = NSPredicate(format: "count == %d", before - 1)
        wait(for: [XCTNSPredicateExpectation(predicate: expectation, object: cards)], timeout: 10)
    }

    /// L'onglet Recherche range les pièces jointes de toutes les notes par rubrique (décision D92).
    @MainActor
    func testSearchTabBrowsesAttachmentsByGroup() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-attachments"]
        app.launch()
        app.tabBars.buttons["Recherche"].tap()

        for group in ["media", "drawings", "documents", "audio", "links", "places"] {
            let row = app.buttons["search.attachments.\(group)"]
            XCTAssertTrue(row.waitForExistence(timeout: 20), "La rubrique \(group) est proposée")
        }
        snapshot("recherche-pieces-jointes", app)

        app.buttons["search.attachments.documents"].tap()
        let document = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Contrat de location")).firstMatch
        XCTAssertTrue(document.waitForExistence(timeout: 10), "Le PDF est dans les documents")
        snapshot("pieces-jointes-documents", app)
        document.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10), "Toucher une pièce jointe ouvre sa note")
    }

    @MainActor
    func testDrawingsAreShownAsThumbnails() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-attachments"]
        app.launch()
        app.tabBars.buttons["Recherche"].tap()
        let row = app.buttons["search.attachments.drawings"]
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Dessin")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 10))
        snapshot("pieces-jointes-dessins", app)
    }

    @MainActor
    func testFilterKeepsNotesWithAttachments() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-attachments"]
        app.launch()
        app.tabBars.buttons["Notes"].tap()
        let demo = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pièces jointes")).firstMatch
        XCTAssertTrue(demo.waitForExistence(timeout: 20))
        app.openNoteFilter()
        let toggle = app.switches["Avec des pièces jointes"]
        for _ in 0..<4 where !toggle.exists { app.swipeUp() }
        XCTAssertTrue(toggle.exists, "Le critère est dans le filtre")
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertEqual(toggle.value as? String, "1", "La case est cochée")
        app.buttons["filter.done"].tap()
        XCTAssertTrue(app.otherElements["filter.summary"].waitForExistence(timeout: 5), "Le filtre posé se voit")
        XCTAssertTrue(demo.exists, "La note d'exemple a des pièces jointes")
    }

    /// Le texte imprimé dans une photo de la note d'exemple se cherche : la lecture tourne en tâche de fond (D93).
    @MainActor
    func testSearchFindsTextInsideAnImage() {
        let app = XCUIApplication()
        // La recherche dans le texte des images est une fonction Plus (D127).
        app.launchArguments = ["-reset-data", "-demo-attachments", "-fake-plus"]
        app.launch()
        app.tabBars.buttons["Recherche"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("electricite")

        let found = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Dans une image")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 30), "La note est trouvée par le texte de sa photo")
        snapshot("recherche-texte-dans-image", app)
        found.tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
    }
}

/// Transcrire un son d'une note (décision D119). Le moteur de parole d'iOS n'existe pas sur le simulateur : `-fake-transcriber`
/// le remplace par un faux qui rend toujours le même texte.
extension AttachmentsTests {
    @MainActor
    func testASoundCanBeTranscribedAndInsertedIntoTheNote() {
        let app = openDemoNote(extraArguments: ["-fake-transcriber", "-fake-plus"])
        let card = app.descendants(matching: .any)["note.attachment.audio"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.press(forDuration: 1.2)
        let item = app.buttons["Transcription"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Le menu du son doit proposer « Transcription »")
        item.tap()

        let start = app.buttons["transcript.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        snapshot("transcription-debut", app)
        start.tap()
        let text = app.staticTexts["transcript.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 10), "Le texte transcrit doit apparaître")
        XCTAssertEqual(text.label, "Bonjour, ceci est une transcription.")
        snapshot("transcription-texte", app)

        // Inséré dans la note, juste après le son.
        app.buttons["transcript.insert"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 10))
        let body = app.textViews["note.body"].value as? String ?? ""
        XCTAssertTrue(body.contains("Bonjour, ceci est une transcription."), "Le texte transcrit doit être dans la note")
    }

    @MainActor
    func testTheRecorderOffersToTranscribe() {
        let app = openDemoNote(extraArguments: ["-fake-transcriber", "-fake-plus"])
        app.buttons["note.menu.attach"].tap()
        app.buttons["Enregistrer un son"].tap()
        let toggle = app.switches["recorder.transcribe"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "La feuille d'enregistrement doit proposer « Transcrire ensuite »")
        snapshot("enregistreur-transcrire", app)
    }
}

/// Tracer la courbe d'une fonction dans une note (décision D119).
extension AttachmentsTests {
    @MainActor
    func testAFunctionGraphCanBeAddedAndChanged() {
        let app = XCUIApplication()
        // Les graphiques sont réservés à Minglezy Plus (D129) : la porte est vérifiée dans `PlusTests`.
        app.launchArguments = ["-reset-data", "-fake-plus"]
        app.launch()
        app.buttons["Nouvelle note"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5))
        app.buttons["note.menu.attach"].tap()
        app.buttons["Graphique"].tap()

        let field = app.textFields["graph.function"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("des mots")
        XCTAssertTrue(app.staticTexts["graph.invalid"].waitForExistence(timeout: 5), "Une fonction invalide doit être signalée")
        XCTAssertFalse(app.buttons["graph.done"].isEnabled)

        field.clearAndType("y = 2x + 1")
        XCTAssertTrue(app.descendants(matching: .any)["graph.preview"].waitForExistence(timeout: 5), "La courbe doit s'afficher")
        snapshot("graphique-saisie", app)
        app.buttons["graph.done"].tap()

        let card = app.descendants(matching: .any)["note.attachment.graph"]
        XCTAssertTrue(card.waitForExistence(timeout: 10), "La carte du graphique doit entrer dans la note")
        snapshot("graphique-carte", app)

        // Un toucher rouvre la fonction pour la changer.
        card.tap()
        let again = app.textFields["graph.function"]
        XCTAssertTrue(again.waitForExistence(timeout: 5))
        XCTAssertEqual(again.value as? String, "y = 2x + 1")
        again.clearAndType("f(x) = x²")
        app.buttons["graph.done"].tap()
        // La carte est un bouton dont le libellé commence par la fonction.
        let updated = NSPredicate { _, _ in card.exists && card.label.hasPrefix("f(x) = x²") }
        XCTAssertEqual(
            XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: updated, object: nil)], timeout: 10), .completed,
            "La carte doit montrer la nouvelle fonction")
    }
}

private extension XCUIElement {
    /// Efface le contenu d'un champ puis tape le texte.
    func clearAndType(_ text: String) {
        tap()
        let current = (value as? String) ?? ""
        typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: current.count) + text)
    }
}
