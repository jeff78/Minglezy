import XCTest

@MainActor
final class TasksTests: XCTestCase {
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

    /// Bascule un interrupteur de formulaire en touchant l'interrupteur lui-même, à droite de la ligne.
    private func flip(_ label: String, in app: XCUIApplication) {
        app.switches[label].coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    /// Balaie une ligne vers la gauche jusqu'à voir l'action Supprimer, puis la touche.
    /// Le geste ne s'ouvre pas toujours du premier coup dans les tests.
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

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"]
        app.launch()
        return app
    }

    /// Un champ du formulaire, quel que soit le type d'élément que SwiftUI lui donne.
    private func field(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// La ligne d'une tâche dans une liste : un bouton dont l'intitulé commence par son titre.
    private func taskRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// Appui long sur le bouton plus, puis choix de la tâche. L'appui long est réessayé :
    /// le menu ne s'ouvre pas toujours au premier essai juste après le lancement.
    private func openNewTask(in app: XCUIApplication) {
        for _ in 1...3 {
            app.buttons["Nouvelle note"].press(forDuration: 1.0)
            if app.buttons["Tâche"].waitForExistence(timeout: 3) {
                app.buttons["Tâche"].tap()
                break
            }
        }
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5), "Le menu du bouton plus doit proposer une tâche")
    }

    private func createTask(titled title: String, in app: XCUIApplication, configure: () -> Void = {}) {
        openNewTask(in: app)
        field("task.title", in: app).typeText(title)
        configure()
        app.buttons["Terminé"].tap()
    }

    func testLongPressMenuOffersNoteTaskAndPhoto() {
        let app = launch()
        app.buttons["Nouvelle note"].press(forDuration: 1.0)

        XCTAssertTrue(app.buttons["Note"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Tâche"].exists)
        XCTAssertTrue(app.buttons["Photo"].exists)
    }

    func testPhotoEntryOpensTheCamera() {
        let app = launch()
        app.buttons["Nouvelle note"].press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Photo"].waitForExistence(timeout: 5))
        app.buttons["Photo"].tap()

        // La prise de vue elle-même ne peut pas être testée : la caméra du simulateur ne produit pas de photo.
        // Avec une caméra, l'appareil photo s'ouvre. Sans caméra, comme sur le simulateur d'Xcode 27, l'app se replie
        // sur la photothèque (décision D18). Dans les deux cas, un sélecteur de photos s'ouvre tout seul.
        let shutter = app.buttons["PhotoCapture"]
        let library = app.buttons.matching(NSPredicate(format: "label IN {'Collections', 'Albums'}")).firstMatch
        let opened = shutter.waitForExistence(timeout: 10) || library.waitForExistence(timeout: 5)
        XCTAssertTrue(opened, "L'appareil photo, ou à défaut la photothèque, doit s'ouvrir tout seul")
    }

    func testPlusButtonOnTasksTabCreatesATask() {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        app.buttons["Nouvelle tâche"].tap()

        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5), "Un simple appui sur le bouton plus crée une tâche")
        field("task.title", in: app).typeText("Réserver le train")
        app.buttons["Terminé"].tap()

        XCTAssertTrue(taskRow("Réserver le train", in: app).waitForExistence(timeout: 5))
    }

    func testEmptyTasksTabOffersToAddATask() {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.staticTexts["Aucune tâche"].waitForExistence(timeout: 5))
        shot("vide-taches")

        app.buttons["Ajouter une tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5), "L'écran vide propose d'ajouter une tâche")
        field("task.title", in: app).typeText("Ranger le bureau")
        app.buttons["Terminé"].tap()

        XCTAssertTrue(taskRow("Ranger le bureau", in: app).waitForExistence(timeout: 5))
    }

    func testEachPriorityHasItsOwnFlagInTheList() {
        let app = launch()
        createTask(titled: "Tâche urgente", in: app) { app.buttons["Haute"].tap() }
        createTask(titled: "Tâche importante", in: app) { app.buttons["Moyenne"].tap() }
        createTask(titled: "Tâche banale", in: app)
        createTask(titled: "Tâche pour plus tard", in: app) { app.buttons["Basse"].tap() }

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Tâche banale", in: app).waitForExistence(timeout: 5))
        shot("priorites")

        XCTAssertTrue(taskRow("Tâche urgente", in: app).label.contains("Priorité haute"))
        XCTAssertTrue(taskRow("Tâche importante", in: app).label.contains("Priorité moyenne"))
        XCTAssertTrue(taskRow("Tâche pour plus tard", in: app).label.contains("Priorité basse"))
        XCTAssertFalse(taskRow("Tâche banale", in: app).label.contains("Priorité"), "Sans priorité, pas de drapeau")
    }

    func testCreateTaskAppearsInTasksTab() {
        let app = launch()
        createTask(titled: "Appeler le dentiste", in: app)

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Sans date"].exists)
    }

    func testEmptyTaskIsNotKept() {
        let app = launch()
        openNewTask(in: app)
        app.buttons["Terminé"].tap()

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.staticTexts["Aucune tâche"].waitForExistence(timeout: 5))
    }

    func testTaskDueTodayShowsOnHome() {
        let app = launch()
        createTask(titled: "Payer le loyer", in: app) {
            flip("Échéance", in: app)
            shot("due-1-formulaire")
        }
        shot("due-2-accueil")

        XCTAssertTrue(taskRow("Payer le loyer", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Aujourd'hui"].firstMatch.exists)
    }

    func testCompleteTaskMovesItToDone() {
        let app = launch()
        createTask(titled: "Envoyer la facture", in: app)
        app.tabBars.buttons["Tâches"].tap()

        let complete = app.buttons["Terminer la tâche"]
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        complete.tap()

        XCTAssertTrue(app.staticTexts["Terminées"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Rouvrir la tâche"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Terminer la tâche"].exists)
    }

    func testSwipeToDeleteTask() {
        let app = launch()
        createTask(titled: "À oublier", in: app)
        app.tabBars.buttons["Tâches"].tap()

        let row = taskRow("À oublier", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        swipeToDelete(row, in: app)

        XCTAssertTrue(app.staticTexts["Aucune tâche"].waitForExistence(timeout: 5))
    }

    func testEditTaskTitle() {
        let app = launch()
        createTask(titled: "Version un", in: app)
        app.tabBars.buttons["Tâches"].tap()

        taskRow("Version un", in: app).tap()
        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        title.typeText(" modifiée")
        app.buttons["Terminé"].tap()

        XCTAssertTrue(taskRow("Version un modifiée", in: app).waitForExistence(timeout: 5))
    }

    func testConvertNoteToTask() {
        let app = launch()
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("Acheter du pain")

        app.buttons["Plus d'actions"].tap()
        app.buttons["Transformer en tâche"].tap()

        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Acheter du pain", "Le titre de la tâche vient de la note")
        XCTAssertTrue(app.buttons["Voir la note d'origine"].exists, "La tâche reste liée à sa note")
        app.buttons["task.done"].tap()
        app.buttons["note.done"].tap()

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Acheter du pain", in: app).waitForExistence(timeout: 5))
    }

    func testReminderAsksPermissionAndShowsDatePicker() {
        addUIInterruptionMonitor(withDescription: "Autorisation des notifications") { alert in
            for label in ["Autoriser", "Allow", "OK"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        let app = launch()
        openNewTask(in: app)
        field("task.title", in: app).typeText("Réunion")

        flip("Rappel", in: app)
        shot("rappel-1-apres-bascule")
        // Le moniteur d'interruption ne réagit qu'à la prochaine action dans l'app.
        app.tap()

        XCTAssertTrue(app.staticTexts["Quand"].waitForExistence(timeout: 5), "Le choix de l'heure apparaît une fois le rappel activé")
    }

    func testTasksTour() {
        let app = launch()
        createTask(titled: "Appeler le dentiste", in: app) {
            app.buttons["Haute"].tap()
        }
        createTask(titled: "Payer le loyer", in: app) {
            flip("Échéance", in: app)
        }
        createTask(titled: "Acheter du pain", in: app)
        createTask(titled: "Envoyer la facture", in: app)

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Acheter du pain", in: app).waitForExistence(timeout: 5))
        app.buttons.matching(identifier: "Terminer la tâche").element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Terminées"].waitForExistence(timeout: 5))
        shot("tour-taches")
    }
}

// MARK: - Calendrier

extension TasksTests {
    /// Le bouton d'un jour du calendrier, repéré comme dans `TaskCalendarView.identifier(of:calendar:)`.
    private func dayButton(_ date: Date, in app: XCUIApplication) -> XCUIElement {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        let identifier = String(format: "calendar.day.%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        return app.buttons[identifier]
    }

    private func openCalendar(in app: XCUIApplication) {
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.buttons["tasks.viewMode"].waitForExistence(timeout: 5), "Le bouton du calendrier est dans la barre")
        app.buttons["tasks.viewMode"].tap()
        XCTAssertTrue(app.buttons["Afficher la liste"].waitForExistence(timeout: 5), "Le bouton propose de revenir à la liste")
    }

    /// Attend qu'un élément ait un intitulé qui contient (ou non) un texte.
    private func waitForLabel(of element: XCUIElement, toContain text: String, timeout: TimeInterval = 5) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", text), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func testCalendarAddsATaskOnTheSelectedDay() {
        let app = launch()
        openCalendar(in: app)
        let today = dayButton(.now, in: app)
        XCTAssertTrue(today.waitForExistence(timeout: 5), "Aujourd'hui est dans la grille")
        XCTAssertTrue(app.staticTexts["Aucune tâche ce jour-là."].exists)

        app.buttons["calendar.add"].tap()
        let title = field("task.title", in: app)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.typeText("Appeler le dentiste")
        app.buttons["task.done"].tap()

        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5), "La tâche est dans la liste du jour")
        XCTAssertTrue(waitForLabel(of: today, toContain: "1 tâche"), "Le jour annonce sa tâche")
        shot("calendrier")

        app.buttons["tasks.viewMode"].tap()
        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5), "La tâche est aussi dans la liste")
        XCTAssertTrue(app.staticTexts["Aujourd'hui"].exists, "Elle garde l'échéance du jour touché")
    }

    func testCalendarChangesMonthAndComesBackToToday() {
        let app = launch()
        openCalendar(in: app)
        let month = app.staticTexts["calendar.month"]
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        let current = month.label
        XCTAssertFalse(app.buttons["calendar.today"].exists, "Déjà sur aujourd'hui")

        app.buttons["Mois suivant"].tap()
        XCTAssertTrue(app.buttons["calendar.today"].waitForExistence(timeout: 5))
        XCTAssertNotEqual(month.label, current)

        app.buttons["Mois précédent"].tap()
        app.buttons["Mois précédent"].tap()
        XCTAssertNotEqual(month.label, current)

        app.buttons["calendar.today"].tap()
        XCTAssertTrue(waitForLabel(of: month, toContain: current))
        XCTAssertTrue(dayButton(.now, in: app).exists)
    }
}
