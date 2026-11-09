import XCTest

/// Minglezy Plus : l'écran d'abonnement n'apparaît que sur demande, et les fonctions Plus s'ouvrent avec l'abonnement.
/// `-fake-plus` et `-fake-plus-off` fixent l'état de l'abonnement.
@MainActor
final class PlusTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"] + arguments
        app.launch()
        return app
    }

    private func shot(_ name: String, _ app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testNoPaywallBeforeTheFirstNote() {
        let app = launch([])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.otherElements["plus.sheet"].exists, "Aucun écran payant avant la première note")
    }

    func testSubscriptionScreenOffersRestoreAndCloses() {
        let app = launch(["-fake-plus-off"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5))
        app.buttons["settings.plus.discover"].tap()

        let sheet = app.otherElements["plus.sheet"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 8), "L'écran d'abonnement s'ouvre")
        XCTAssertTrue(app.staticTexts["Minglezy Plus"].waitForExistence(timeout: 5))
        // Le bouton de restauration exigé par l'App Store vient de StoreKit, dans la langue du système.
        let restore = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'restaur' OR label CONTAINS[c] 'restore' OR label CONTAINS[c] 'rétabl'")
        ).firstMatch
        let found = restore.waitForExistence(timeout: 15)
        shot("abonnement", app)
        XCTAssertTrue(found, "Le bouton pour restaurer les achats est sur l'écran d'abonnement")

        // StoreKit fournit lui-même le bouton de fermeture de la feuille d'abonnement.
        let close = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'ferm' OR label CONTAINS[c] 'close' OR label CONTAINS[c] 'dismiss'")
        ).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        close.tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5), "On revient aux réglages")
    }

    func testSettingsOffersPlusAndRestore() {
        let app = launch(["-fake-plus-off"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["settings.plus.restore"].exists, "Exigence de l'App Store : restaurer les achats")
        app.buttons["settings.plus.discover"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8))
    }

    func testPrivacyPolicyOpensInsideTheApp() {
        let app = launch(["-fake-plus-off"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5))
        app.buttons["settings.plus.discover"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8))

        // Le lien de StoreKit, dans la langue du système, ouvre la politique de l'app et non une page web.
        let link = app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] 'confidentialité' OR label CONTAINS[c] 'privacy'")
        ).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 15), "Le lien vers la politique de confidentialité est sur l'écran d'abonnement")
        link.tap()
        XCTAssertTrue(app.staticTexts["Dans iCloud"].waitForExistence(timeout: 8), "La politique s'affiche dans l'app")
        shot("confidentialite", app)

        // La flèche de retour du système ramène à l'écran d'abonnement. Les réglages, dessous, ont leur propre barre.
        app.navigationBars["Confidentialité"].buttons.firstMatch.tap()
        XCTAssertTrue(link.waitForExistence(timeout: 5), "On revient à l'écran d'abonnement")
        XCTAssertFalse(app.staticTexts["Dans iCloud"].exists)
    }

    func testSettingsShowsPlusIsActive() {
        let app = launch(["-fake-plus"])
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["settings.plus.active"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings.plus.discover"].exists)
    }

    // MARK: - Les fonctions réservées (décision D127)

    private func openSubscriptionScreen(_ app: XCUIApplication) {
        app.buttons["settings.open"].tap()
        XCTAssertTrue(app.buttons["settings.plus.discover"].waitForExistence(timeout: 5))
        app.buttons["settings.plus.discover"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "L'écran d'abonnement s'ouvre")
    }

    func testSubscriptionScreenListsTheReservedFeaturesAndTheGuarantee() {
        let app = launch(["-fake-plus-off"])
        openSubscriptionScreen(app)

        // La vue d'abonnement d'Apple n'expose pas les identifiants de son contenu : on cherche les textes visibles.
        func text(_ beginning: String) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", beginning)).firstMatch
        }
        XCTAssertTrue(text("Verrouille tes notes").waitForExistence(timeout: 10), "Le verrou est annoncé")
        shot("abonnement-fonctions", app)
        XCTAssertTrue(text("Dossiers intelligents").exists, "Les dossiers intelligents sont annoncés")
        XCTAssertTrue(text("Cherche dans tes images et tes PDF").exists, "La recherche dans les images est annoncée")
        // Les fonctions de tâches (D128).
        XCTAssertTrue(text("Plusieurs rappels par tâche").exists, "Les rappels en plus sont annoncés")
        XCTAssertTrue(text("Listes de tâches intelligentes").exists, "Les listes intelligentes de tâches sont annoncées")
        XCTAssertTrue(text("Blocs de temps").exists, "Les blocs de temps sont annoncés")
        // Les fonctions de notes ajoutées par D129.
        XCTAssertTrue(text("Calcule dans tes notes").exists, "Les calculs sont annoncés")
        XCTAssertTrue(text("Graphiques").exists, "Les graphiques sont annoncés")
        XCTAssertTrue(text("Transcris tes enregistrements").exists, "La transcription est annoncée")
        XCTAssertTrue(text("Historique des notes partagées").exists, "L'historique est annoncé")
        // La collaboration n'est pas encore réservée : on ne vend pas ce qui reste gratuit.
        XCTAssertFalse(text("Partage et écris à plusieurs").exists)
        XCTAssertTrue(text("Si ton abonnement s'arrête, rien ne disparaît").exists, "La garantie de fin d'abonnement est écrite")
    }

    func testCreatingASmartFolderOpensTheSubscriptionScreenWithoutPlus() {
        let app = launch(["-fake-plus-off"])
        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.buttons["spaces.options"].waitForExistence(timeout: 10))
        app.buttons["spaces.options"].tap()
        app.buttons["spaces.newSmartFolder"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Sans Plus, l'écran d'abonnement s'ouvre")
        XCTAssertFalse(app.textFields["smartfolder.name"].exists, "La création ne s'ouvre pas")
    }

    func testCreatingASmartFolderIsOpenWithPlus() {
        let app = launch(["-fake-plus"])
        app.tabBars.buttons["Dossiers"].tap()
        XCTAssertTrue(app.buttons["spaces.options"].waitForExistence(timeout: 10))
        app.buttons["spaces.options"].tap()
        app.buttons["spaces.newSmartFolder"].tap()
        XCTAssertTrue(app.textFields["smartfolder.name"].waitForExistence(timeout: 8), "Avec Plus, la création s'ouvre")
        XCTAssertFalse(app.otherElements["plus.sheet"].exists)
    }

    func testSavingAFilterAsASmartFolderOpensTheSubscriptionScreenWithoutPlus() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-data", "-fake-plus-off"]
        app.launch()
        XCTAssertTrue(app.buttons["notes.filter"].waitForExistence(timeout: 20))
        app.buttons["notes.filter"].tap()
        XCTAssertTrue(app.buttons["tag.chip.voyage"].waitForExistence(timeout: 5))
        app.buttons["tag.chip.voyage"].tap()
        let save = app.buttons["filter.save"]
        for _ in 0..<4 where !save.exists { app.swipeUp() }
        save.tap()
        // La feuille de filtre se ferme, puis l'écran d'abonnement s'ouvre. Le nom n'est jamais demandé.
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 10), "Sans Plus, l'écran d'abonnement s'ouvre")
        XCTAssertFalse(app.alerts.textFields.firstMatch.exists)
    }

    func testLockingANewNoteNeedsPlusButAnExistingLockedNoteStillOpens() {
        // Avec Plus : une note est verrouillée.
        let app = launch(["-fake-plus"])
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        app.textFields["note.title"].tap()
        app.textFields["note.title"].typeText("Coffre")
        body.tap()
        body.typeText("Code 4821")
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lock"].tap()
        for field in ["lock.password", "lock.confirmation"] {
            app.secureTextFields[field].tap()
            app.secureTextFields[field].typeText("motdepasse1")
        }
        app.buttons["lock.submit"].tap()
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.lockNow"].tap()
        XCTAssertTrue(app.staticTexts["Cette note est verrouillée."].waitForExistence(timeout: 5))
        app.terminate()

        // L'abonnement s'arrête : la note s'ouvre toujours avec son mot de passe, et le verrou se retire.
        let ended = XCUIApplication()
        ended.launchArguments = ["-fake-plus-off"]
        ended.launch()
        XCTAssertTrue(ended.staticTexts["Coffre"].firstMatch.waitForExistence(timeout: 20))
        ended.staticTexts["Coffre"].firstMatch.tap()
        XCTAssertTrue(ended.secureTextFields["lock.password"].waitForExistence(timeout: 5))
        ended.secureTextFields["lock.password"].tap()
        ended.secureTextFields["lock.password"].typeText("motdepasse1")
        ended.buttons["lock.submit"].tap()
        let reopened = ended.textViews["note.body"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 5), "Sans abonnement, une note déjà verrouillée s'ouvre")
        XCTAssertEqual(reopened.value as? String, "Code 4821")
        ended.buttons["Plus d'actions"].tap()
        XCTAssertTrue(ended.buttons["note.menu.removeLock"].waitForExistence(timeout: 5), "Retirer le verrou reste possible")
        ended.buttons["note.menu.removeLock"].tap()

        // Verrouiller de nouveau demande Plus.
        ended.buttons["Plus d'actions"].tap()
        XCTAssertTrue(ended.buttons["note.menu.lock"].waitForExistence(timeout: 5))
        ended.buttons["note.menu.lock"].tap()
        XCTAssertTrue(ended.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Verrouiller une note demande Plus")
        shot("verrou-sans-plus", ended)
    }

    func testSearchHidesImageTextWithoutPlusAndSaysSo() {
        let app = launch(["-demo-attachments", "-fake-plus-off"])
        app.tabBars.buttons["Recherche"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("electricite")

        // La lecture des images tourne en tâche de fond : l'indice arrive quand elle a fini.
        let hint = app.descendants(matching: .any)["search.mediaHint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 60), "Sans Plus, l'écran dit que des notes contiennent le mot dans une image")
        let found = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Dans une image")).firstMatch
        XCTAssertFalse(found.exists, "La note n'est pas montrée sans Plus")
        shot("recherche-image-sans-plus", app)

        app.buttons["search.mediaPlus"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Le bouton ouvre l'écran d'abonnement")
    }

    func testSearchStillFindsOrdinaryTextWithoutPlus() {
        let app = launch(["-demo-data", "-fake-plus-off"])
        app.tabBars.buttons["Recherche"].tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        field.tap()
        field.typeText("lisbonne")
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Itinéraire")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10), "Le texte ordinaire se cherche sans Plus")
        XCTAssertFalse(app.descendants(matching: .any)["search.mediaHint"].exists, "Aucun indice quand rien n'est caché")
    }

    // MARK: - Calculs, graphiques, transcription (D129)

    func testTypingACalculationWithoutPlusKeepsTheSignAndSaysSo() {
        let app = launch(["-fake-plus-off"])
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        body.typeText("12 * 3 =")
        let hint = app.descendants(matching: .any)["note.calc.hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 5), "Sans Plus, une phrase dit que les calculs sont dans Minglezy Plus")
        XCTAssertEqual(body.value as? String, "12 * 3 =", "Le signe reste ce qu'on a tapé")
        XCTAssertFalse(app.otherElements["plus.sheet"].exists, "La frappe n'est pas coupée par l'écran d'abonnement")
        shot("calcul-sans-plus", app)

        app.buttons["note.calc.plus"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Le bouton ouvre l'écran d'abonnement")
    }

    func testAddingAGraphNeedsPlus() {
        let app = launch(["-fake-plus-off"])
        app.buttons["Nouvelle note"].tap()
        XCTAssertTrue(app.textViews["note.body"].waitForExistence(timeout: 5))
        app.buttons["note.menu.attach"].tap()
        app.buttons["Graphique"].tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Sans Plus, l'écran d'abonnement s'ouvre")
        XCTAssertFalse(app.textFields["graph.function"].exists)
    }

    func testTranscribingNeedsPlus() {
        let app = launch(["-demo-attachments", "-fake-transcriber", "-fake-plus-off"])
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pièces jointes")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        row.tap()
        let card = app.descendants(matching: .any)["note.attachment.audio"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        card.press(forDuration: 1.2)
        let item = app.buttons["Transcription"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "La feuille de transcription s'ouvre sans Plus")
        item.tap()
        let start = app.buttons["transcript.start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        start.tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Transcrire demande Plus")
        XCTAssertFalse(app.staticTexts["transcript.text"].exists)
    }

    // MARK: - Historique des versions (D129)

    private func openSharedNote(_ title: String, in app: XCUIApplication) -> XCUIElement {
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20), "La note partagée doit arriver")
        row.tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        return body
    }

    func testVersionHistoryNeedsPlus() {
        let app = launch(["-demo-shared", "-fake-plus-off"])
        _ = openSharedNote("Liste de courses partagée", in: app)
        app.buttons["Plus d'actions"].tap()
        let item = app.buttons["note.menu.versions"]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Une note partagée propose l'historique")
        item.tap()
        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Sans Plus, l'écran d'abonnement s'ouvre")
    }

    func testVersionHistoryListsAndRestoresAVersion() {
        let app = launch(["-demo-shared", "-fake-plus"])
        let body = openSharedNote("Liste de courses partagée", in: app)
        body.tap()
        body.typeText(" complet")
        // L'enregistrement suit la frappe d'une demi-seconde.
        sleep(2)

        app.buttons["Plus d'actions"].tap()
        app.buttons["note.menu.versions"].tap()
        let rows = app.buttons.matching(identifier: "versions.row")
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10), "Les versions sont listées")
        XCTAssertEqual(rows.count, 2, "La version de départ et la modification")
        shot("historique-versions", app)

        // La plus ancienne, celle d'avant la frappe.
        rows.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["versions.text"].waitForExistence(timeout: 5))
        app.buttons["versions.restore"].tap()
        app.buttons["versions.confirmRestore"].firstMatch.tap()
        XCTAssertTrue(body.waitForExistence(timeout: 10))
        let text = body.value as? String ?? ""
        XCTAssertFalse(text.contains("complet"), "La note reprend le contenu de la version remise")
    }
}
