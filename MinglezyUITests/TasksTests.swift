import XCTest

// Les parcours de l'onglet Tâches partagent leurs aides privées, donc ils restent dans un seul fichier.
// swiftlint:disable file_length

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

    /// Fait défiler le formulaire jusqu'à ce que l'élément soit touchable : sous le clavier, il peut être hors de l'écran.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 1...5 where !element.isHittable {
            app.swipeUp()
        }
    }

    private func createTask(titled title: String, in app: XCUIApplication, configure: () -> Void = {}) {
        openNewTask(in: app)
        field("task.title", in: app).typeText(title)
        configure()
        app.buttons["task.done"].tap()
    }

    func testLongPressMenuOffersNoteAndTaskButNoPhoto() {
        let app = launch()
        app.buttons["Nouvelle note"].press(forDuration: 1.0)

        XCTAssertTrue(app.buttons["Note"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Tâche"].exists)
        XCTAssertFalse(app.buttons["Photo"].exists, "La photo ne se choisit plus depuis le bouton plus (D70)")
    }

    func testPlusButtonOnTasksTabCreatesATask() {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        app.buttons["Nouvelle tâche"].tap()

        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5), "Un simple appui sur le bouton plus crée une tâche")
        field("task.title", in: app).typeText("Réserver le train")
        app.buttons["task.done"].tap()

        XCTAssertTrue(taskRow("Réserver le train", in: app).waitForExistence(timeout: 5))
    }

    func testEmptyTasksTabOffersToAddATask() {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.staticTexts["Les tâches que tu crées apparaîtront ici avec leur échéance."].waitForExistence(timeout: 5), "L'onglet vide explique ce qui s'y trouvera")
        shot("vide-taches")

        // La ligne d'ajout est là dès le départ, et le clavier reste ouvert d'une tâche à la suivante.
        let quickAdd = field("tasks.quickAdd", in: app)
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5), "L'onglet vide propose d'ajouter une tâche")
        quickAdd.tap()
        quickAdd.typeText("Ranger le bureau\n")
        quickAdd.typeText("Payer le loyer\n")

        XCTAssertTrue(taskRow("Ranger le bureau", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(taskRow("Payer le loyer", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(taskRow("Ranger le bureau", in: app).label.contains("Aujourd'hui"), "Une tâche ajoutée ainsi n'a pas d'échéance")
        XCTAssertLessThan(
            taskRow("Ranger le bureau", in: app).frame.minY, taskRow("Payer le loyer", in: app).frame.minY,
            "Les tâches sans date gardent l'ordre de saisie"
        )
    }

    func testEmptyTaskIsNotKept() {
        let app = launch()
        openNewTask(in: app)
        app.buttons["task.cancel"].tap()

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.staticTexts["Les tâches que tu crées apparaîtront ici avec leur échéance."].waitForExistence(timeout: 5))
    }

    func testTaskDueTodayShowsInTasksTab() {
        let app = launch()
        createTask(titled: "Payer le loyer", in: app) {
            flip("Échéance", in: app)
            shot("due-1-formulaire")
        }

        app.tabBars.buttons["Tâches"].tap()
        shot("due-2-taches")
        XCTAssertTrue(taskRow("Payer le loyer", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(of: taskRow("Payer le loyer", in: app), toContain: "Aujourd'hui"), "La ligne montre son échéance")
    }

    func testCompleteTaskMovesItToDone() {
        let app = launch()
        createTask(titled: "Envoyer la facture", in: app)
        app.tabBars.buttons["Tâches"].tap()

        let complete = app.buttons["task.complete"]
        XCTAssertTrue(complete.waitForExistence(timeout: 5))
        complete.tap()

        XCTAssertTrue(app.staticTexts["Terminées"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["task.reopen"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["task.complete"].exists)
    }

    func testSwipeToDeleteTask() {
        let app = launch()
        createTask(titled: "À oublier", in: app)
        app.tabBars.buttons["Tâches"].tap()

        let row = taskRow("À oublier", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        swipeToDelete(row, in: app)

        XCTAssertTrue(app.staticTexts["Les tâches que tu crées apparaîtront ici avec leur échéance."].waitForExistence(timeout: 5))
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
        app.buttons["task.done"].tap()

        XCTAssertTrue(taskRow("Version un modifiée", in: app).waitForExistence(timeout: 5))
    }

    func testTaskChecklistKeepsItsItemsAndShowsProgress() {
        let app = launch()
        createTask(titled: "Courses", in: app) {
            let add = field("task.checklist.add", in: app)
            reveal(add, in: app)
            add.tap()
            add.typeText("Lait\n")
            add.typeText("Pain\n")
        }

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Courses", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["0 sur 2"].waitForExistence(timeout: 5), "La ligne montre l'avancement de la liste")

        // On rouvre la tâche, on coche le premier élément.
        taskRow("Courses", in: app).tap()
        XCTAssertTrue(app.textFields["Lait"].waitForExistence(timeout: 5), "Les éléments sont enregistrés")
        XCTAssertTrue(app.textFields["Pain"].exists)
        app.buttons["Terminer l'élément"].firstMatch.tap()
        app.buttons["task.done"].tap()
        XCTAssertTrue(app.staticTexts["1 sur 2"].waitForExistence(timeout: 5))
        shot("tache-liste")
    }

    func testFactorySettingsStartWithTheCalendarInMonthTitlesAndCompactRows() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-factory-settings"]
        app.launch()

        // L'onglet Tâches s'ouvre directement sur le calendrier, avec le mois ouvert et sans bouton pour le déplier.
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.buttons["calendar.month"].waitForExistence(timeout: 10), "L'onglet s'ouvre sur le calendrier")
        XCTAssertFalse(app.buttons["calendar.expand"].exists, "Le mois est ouvert d'office")

        // Les choix de départ se lisent dans le menu « … » (D132) : la coche est sur Mois, Titres et Compactes.
        app.buttons["tasks.options"].tap()
        app.buttons["tasks.presentation"].tap()
        for option in ["Mois", "Titres dans les jours", "Compactes"] {
            let item = app.buttons[option].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), option)
            XCTAssertTrue(item.isSelected, "Choisi au départ : \(option)")
        }
    }

    func testCompactSettingMakesTaskRowsShorterAndComesBack() {
        let app = launch()
        createTask(titled: "Courses", in: app) {
            let add = field("task.checklist.add", in: app)
            reveal(add, in: app)
            add.tap()
            add.typeText("Lait\n")
            add.typeText("Pain\n")
        }
        createTask(titled: "Bravo", in: app)
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Bravo", in: app).waitForExistence(timeout: 5))
        func pitch() -> CGFloat { abs(taskRow("Courses", in: app).frame.minY - taskRow("Bravo", in: app).frame.minY) }
        let comfortable = pitch()

        app.chooseTaskPresentation("Compactes")
        XCTAssertTrue(taskRow("Bravo", in: app).waitForExistence(timeout: 5))
        XCTAssertLessThan(pitch(), comfortable - 5, "En compact, une ligne prend moins de place")
        XCTAssertTrue(app.staticTexts["0 sur 2"].exists, "L'avancement de la liste reste visible, à droite du titre")

        app.chooseTaskPresentation("Confortables")
        XCTAssertTrue(taskRow("Bravo", in: app).waitForExistence(timeout: 5))
        XCTAssertEqual(pitch(), comfortable, accuracy: 1, "Le confortable rend aux lignes leur hauteur")
    }

    func testDraggingAChecklistItemByItsHandleChangesItsPlaceAndKeepsIt() {
        let app = launch()
        createTask(titled: "Courses", in: app) {
            let add = field("task.checklist.add", in: app)
            reveal(add, in: app)
            add.tap()
            add.typeText("Lait\n")
            add.typeText("Pain\n")
            add.typeText("Oeufs\n")
        }
        app.tabBars.buttons["Tâches"].tap()
        taskRow("Courses", in: app).tap()
        XCTAssertTrue(app.textFields["Oeufs"].waitForExistence(timeout: 5))
        XCTAssertLessThan(app.textFields["Lait"].frame.minY, app.textFields["Oeufs"].frame.minY, "Au départ, Lait est avant Oeufs")

        // On lâche Lait vers le bas de la liste. Dans le simulateur, l'endroit exact du dépôt varie d'une ligne (comme en D101) :
        // on vérifie que Lait a quitté la tête de liste, pas sa place précise.
        // La priorité a sa section au-dessus de la liste (D135) : on fait défiler pour que la liste ne touche pas le bas de
        // l'écran, où un glissé se perd.
        app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 4))
            .press(forDuration: 0.05, thenDragTo: app.navigationBars.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1.5)))
        let handles = app.descendants(matching: .any).matching(identifier: "task.checklist.handle")
        XCTAssertEqual(handles.count, 3)
        let bottom = handles.element(boundBy: 2).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        handles.element(boundBy: 0).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.0, thenDragTo: bottom)
        let moved = NSPredicate { _, _ in app.textFields["Lait"].frame.minY > app.textFields["Pain"].frame.minY }
        let reordered = XCTNSPredicateExpectation(predicate: moved, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [reordered], timeout: 8), .completed, "Lait est passé après Pain")
        app.buttons["task.done"].tap()

        // L'ordre est gardé quand on rouvre la tâche.
        XCTAssertTrue(taskRow("Courses", in: app).waitForExistence(timeout: 5))
        taskRow("Courses", in: app).tap()
        XCTAssertTrue(app.textFields["Oeufs"].waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.textFields["Lait"].frame.minY, app.textFields["Pain"].frame.minY)
    }

    func testTaskCanGetANoteAndLoseIt() {
        let app = launch()
        createTask(titled: "Préparer le voyage", in: app) {
            let add = field("task.note.add", in: app)
            reveal(add, in: app)
            add.tap()
            // Les choix d'une feuille n'ont pas d'identifiant : on les touche par leur intitulé.
            // Le bouton plus de l'onglet, resté dessous, porte le même intitulé : seul celui de la feuille est touchable.
            let choices = app.buttons.matching(NSPredicate(format: "label == %@", "Nouvelle note"))
            XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 5))
            let choice = choices.allElementsBoundByIndex.first { $0.isHittable }
            XCTAssertNotNil(choice, "Le choix « Nouvelle note » est touchable")
            choice?.tap()
            let body = app.textViews["note.body"]
            XCTAssertTrue(body.waitForExistence(timeout: 10))
            body.tap()
            body.typeText("Passeport et billets")
            app.navigationBars.buttons.firstMatch.tap()
            reveal(field("task.note.open", in: app), in: app)
            shot("tache-note")
            reveal(field("task.note.detach", in: app), in: app)
            field("task.note.detach", in: app).tap()
            reveal(field("task.note.add", in: app), in: app)
            XCTAssertTrue(field("task.note.add", in: app).isHittable, "Détachée, on peut en ajouter une autre")
        }
    }

    func testTaskCanLinkAnExistingNote() {
        let app = launch()
        // Une note qui existe déjà.
        app.buttons["Nouvelle note"].tap()
        let body = app.textViews["note.body"]
        XCTAssertTrue(body.waitForExistence(timeout: 5))
        body.typeText("Liste du voyage")
        app.leaveNote()

        createTask(titled: "Faire les valises", in: app) {
            let add = field("task.note.add", in: app)
            reveal(add, in: app)
            add.tap()
            XCTAssertTrue(app.buttons["Choisir une note existante"].waitForExistence(timeout: 5))
            app.buttons["Choisir une note existante"].tap()
            let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Liste du voyage")).firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 8), "La feuille propose les notes qui existent")
            shot("tache-lier-note")
            row.tap()

            reveal(field("task.note.open", in: app), in: app)
            XCTAssertTrue(field("task.note.detach", in: app).exists, "La note choisie est liée, et peut être détachée")
        }

        // Le lien est enregistré : la ligne de la tâche montre sa note.
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Faire les valises", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Liste du voyage"].waitForExistence(timeout: 5), "La ligne montre la note liée")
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

    func testDraggingATaskChangesItsPlaceAndKeepsIt() {
        let app = launch()
        for title in ["Alpha", "Bravo", "Charlie"] { createTask(titled: title, in: app) }
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Charlie", in: app).waitForExistence(timeout: 5))
        XCTAssertLessThan(taskRow("Bravo", in: app).frame.minY, taskRow("Charlie", in: app).frame.minY, "Au départ, Bravo est avant Charlie")

        // Un appui long sur la ligne suffit, sans passer par un mode. On lâche Charlie en haut de la liste.
        let charlie = taskRow("Charlie", in: app)
        let bravo = taskRow("Bravo", in: app)
        let top = taskRow("Alpha", in: app).coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.05))
        charlie.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.6, thenDragTo: top)
        let moved = NSPredicate { _, _ in charlie.frame.minY < bravo.frame.minY }
        let reordered = XCTNSPredicateExpectation(predicate: moved, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [reordered], timeout: 8), .completed, "Charlie est passée devant Bravo")

        // La place est gardée quand on relance l'app.
        app.terminate()
        let again = XCUIApplication()
        again.launchArguments = []
        again.launch()
        again.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Charlie", in: again).waitForExistence(timeout: 10))
        XCTAssertLessThan(taskRow("Charlie", in: again).frame.minY, taskRow("Bravo", in: again).frame.minY)
    }

    func testTasksTour() {
        let app = launch()
        createTask(titled: "Appeler le dentiste", in: app) {
            app.buttons["task.priority"].tap()
            app.buttons["Haute"].tap()
        }
        createTask(titled: "Payer le loyer", in: app) {
            flip("Échéance", in: app)
        }
        createTask(titled: "Acheter du pain", in: app)
        createTask(titled: "Envoyer la facture", in: app)

        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Acheter du pain", in: app).waitForExistence(timeout: 5))
        app.buttons.matching(identifier: "task.complete").element(boundBy: 0).tap()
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

    /// Ouvre le calendrier. Il s'ouvre sur la semaine (D103) : par défaut le test ouvre aussi le mois, que la plupart des parcours utilisent.
    private func openCalendar(in app: XCUIApplication, expandMonth: Bool = true) {
        app.tabBars.buttons["Tâches"].tap()
        app.showTasks(asCalendar: true)
        XCTAssertTrue(app.buttons["calendar.month"].waitForExistence(timeout: 5), "Le calendrier s'affiche")
        guard expandMonth else { return }
        let expand = app.buttons["calendar.expand"]
        XCTAssertTrue(expand.waitForExistence(timeout: 5), "Le bouton ouvre le mois sous la semaine")
        expand.tap()
        XCTAssertTrue(app.buttons["Afficher la semaine"].waitForExistence(timeout: 5))
    }

    func testCalendarOpensOnTheWeekAndTheMonthOpensOnDemand() {
        let app = launch()
        openCalendar(in: app, expandMonth: false)
        XCTAssertTrue(dayButton(.now, in: app).waitForExistence(timeout: 5), "La semaine du jour est là")
        let calendar = Calendar.current
        guard let farDay = calendar.date(byAdding: .day, value: 14, to: .now) else { return XCTFail("Un jour deux semaines plus tard") }
        XCTAssertFalse(dayButton(farDay, in: app).exists, "Les autres semaines ne sont pas affichées")

        app.buttons["calendar.expand"].tap()
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5), "Le mois s'ouvre")
        app.buttons["calendar.expand"].tap()
        let closed = NSPredicate { _, _ in !self.dayButton(farDay, in: app).exists }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: closed, object: nil)], timeout: 5), .completed)

        // Les flèches avancent d'une semaine.
        app.buttons["Semaine suivante"].tap()
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5) || !dayButton(.now, in: app).exists)
    }

    func testScrollingTheDayListClosesTheMonthAndPullingItDownOpensItAgain() {
        let app = launch()
        openCalendar(in: app)
        app.buttons["Nouvelle tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
        field("task.title", in: app).typeText("Rendre les clés")
        app.buttons["task.done"].tap()
        XCTAssertTrue(taskRow("Rendre les clés", in: app).waitForExistence(timeout: 5))
        guard let farDay = Calendar.current.date(byAdding: .day, value: 14, to: .now) else { return XCTFail("Un jour deux semaines plus tard") }
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5), "Le mois est ouvert au départ")

        // Comme dans TickTick : faire défiler la liste vers le haut referme le mois sur la semaine. Le geste part d'une zone vide.
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        blank.press(forDuration: 0.05, thenDragTo: blank.withOffset(CGVector(dx: 0, dy: -200)), withVelocity: .slow, thenHoldForDuration: 0)
        let closed = NSPredicate { _, _ in !self.dayButton(farDay, in: app).exists }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: closed, object: nil)], timeout: 5), .completed)
        XCTAssertTrue(dayButton(.now, in: app).exists, "La semaine reste visible pour y déposer une tâche")
        shot("calendrier-semaine-par-defilement")

        // La tirer vers le bas depuis son début rouvre le mois.
        blank.press(forDuration: 0.05, thenDragTo: blank.withOffset(CGVector(dx: 0, dy: 220)), withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5), "Le mois se rouvre")
    }

    func testTaskTitlesInTheCellsMakeThemTallerAndComeBackToDots() {
        let app = launch()
        openCalendar(in: app, expandMonth: false)
        let today = dayButton(.now, in: app)
        XCTAssertTrue(today.waitForExistence(timeout: 5))
        let dotsHeight = today.frame.height

        // Avec les titres, les cases sont plus hautes, dans la semaine comme dans le mois.
        app.chooseTaskPresentation("Titres dans les jours")
        XCTAssertTrue(dayButton(.now, in: app).waitForExistence(timeout: 5))
        XCTAssertGreaterThan(dayButton(.now, in: app).frame.height, dotsHeight + 10, "Les cases avec titres sont plus hautes")

        app.buttons["Nouvelle tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
        field("task.title", in: app).typeText("Rendre les clés")
        app.buttons["task.done"].tap()
        XCTAssertTrue(taskRow("Rendre les clés", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(of: dayButton(.now, in: app), toContain: "1 tâche"))
        app.buttons["calendar.expand"].tap()
        shot("calendrier-titres")

        // Le doigt qui fait défiler la liste replie le mois aussi avec les titres, la distance suit la hauteur des cases.
        guard let farDay = Calendar.current.date(byAdding: .day, value: 14, to: .now) else { return XCTFail("Un jour deux semaines plus tard") }
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5))
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
        blank.press(forDuration: 0.05, thenDragTo: blank.withOffset(CGVector(dx: 0, dy: -250)), withVelocity: .slow, thenHoldForDuration: 0)
        let closed = NSPredicate { _, _ in !self.dayButton(farDay, in: app).exists }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: closed, object: nil)], timeout: 5), .completed)
        blank.press(forDuration: 0.05, thenDragTo: blank.withOffset(CGVector(dx: 0, dy: 250)), withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5), "Le mois se rouvre")

        // Revenir aux points rend aux cases leur hauteur.
        app.chooseTaskPresentation("Points dans les jours")
        XCTAssertEqual(dayButton(.now, in: app).frame.height, dotsHeight, accuracy: 1, "Les points rendent aux cases leur hauteur")
    }

    func testMonthStyleKeepsTheMonthOpenWithoutTheButton() {
        let app = launch()
        openCalendar(in: app, expandMonth: false)
        // Le style du calendrier se choisit dans le menu « … » de l'onglet (D132).
        app.chooseTaskPresentation("Mois")
        let calendar = Calendar.current
        guard let farDay = calendar.date(byAdding: .day, value: 14, to: .now) else { return XCTFail("Un jour deux semaines plus tard") }
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5), "Le mois est ouvert d'office")
        XCTAssertFalse(app.buttons["calendar.expand"].exists, "Pas de bouton quand le mois reste ouvert")

        // Le doigt qui fait défiler la liste replie le mois aussi dans ce style (D104), même sans tâche, et le rouvre en la tirant.
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
        blank.press(forDuration: 0.05, thenDragTo: blank.withOffset(CGVector(dx: 0, dy: -200)), withVelocity: .slow, thenHoldForDuration: 0)
        let closed = NSPredicate { _, _ in !self.dayButton(farDay, in: app).exists }
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: closed, object: nil)], timeout: 5), .completed)
        blank.press(forDuration: 0.05, thenDragTo: blank.withOffset(CGVector(dx: 0, dy: 220)), withVelocity: .slow, thenHoldForDuration: 0)
        XCTAssertTrue(dayButton(farDay, in: app).waitForExistence(timeout: 5), "Le mois se rouvre")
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

        let quickAdd = field("calendar.quickAdd", in: app)
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5), "Le jour propose d'ajouter une tâche")
        quickAdd.tap()
        quickAdd.typeText("Appeler le dentiste\n")

        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5), "La tâche est dans la liste du jour")
        XCTAssertTrue(waitForLabel(of: today, toContain: "1 tâche"), "Le jour annonce sa tâche")
        shot("calendrier")

        app.showTasks(asCalendar: false)
        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5), "La tâche est aussi dans la liste")
        XCTAssertTrue(
            waitForLabel(of: taskRow("Appeler le dentiste", in: app), toContain: "Aujourd'hui"), "Elle garde l'échéance du jour touché")
    }

    /// D109 : une tâche qui se répète est montrée aux jours où elle reviendra, pas seulement à sa prochaine échéance.
    func testARecurringTaskShowsOnItsNextDaysInTheCalendar() throws {
        let calendar = Calendar.current
        let tomorrow = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: .now)))
        try XCTSkipUnless(calendar.isDate(tomorrow, equalTo: .now, toGranularity: .month), "Le lendemain sort du mois affiché")
        let app = launch()
        createTask(titled: "Arroser les plantes", in: app) {
            flip("Échéance", in: app)
            XCTAssertTrue(app.buttons["task.repeat"].waitForExistence(timeout: 10))
            app.buttons["task.repeat"].tap()
            XCTAssertTrue(app.buttons["Chaque jour"].waitForExistence(timeout: 5))
            app.buttons["Chaque jour"].tap()
        }
        openCalendar(in: app)

        let next = dayButton(tomorrow, in: app)
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        XCTAssertTrue(waitForLabel(of: next, toContain: "1 tâche"), "La case du lendemain annonce la tâche qui revient")
        next.tap()
        let projected = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'calendar.projected.'")).firstMatch
        XCTAssertTrue(projected.waitForExistence(timeout: 5), "La liste du lendemain montre la prochaine fois")
        XCTAssertTrue(projected.label.contains("Arroser les plantes"))
        shot("calendrier-recurrente")

        projected.tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5), "Un toucher ouvre la vraie tâche")
    }

    /// Ajoute des tâches une à une par la ligne « Ajouter une tâche » de la liste, en attendant chacune.
    private func addQuickTasks(_ titles: [String], in app: XCUIApplication) {
        for title in titles {
            let quickAdd = field("tasks.quickAdd", in: app)
            XCTAssertTrue(quickAdd.waitForExistence(timeout: 5))
            quickAdd.tap()
            quickAdd.typeText(title + "\n")
            XCTAssertTrue(taskRow(title, in: app).waitForExistence(timeout: 5), "« \(title) » est ajoutée")
        }
    }

    /// D110 : choisir plusieurs tâches puis les supprimer d'un coup.
    func testSelectingSeveralTasksDeletesThemTogether() {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        addQuickTasks(["Un", "Deux", "Trois"], in: app)

        app.buttons["tasks.options"].tap()
        app.buttons["tasks.select"].tap()
        XCTAssertTrue(app.buttons["tasks.selection.done"].waitForExistence(timeout: 5), "Le mode de choix remplace la barre")
        XCTAssertFalse(app.buttons["tasks.selection.delete"].isEnabled, "Rien n'est choisi : rien à supprimer")

        taskRow("Un", in: app).tap()
        taskRow("Deux", in: app).tap()
        let delete = app.buttons["tasks.selection.delete"]
        XCTAssertTrue(delete.isEnabled)
        XCTAssertTrue(delete.label.contains("2"), "Le bouton dit combien de tâches partent")
        shot("selection-taches")
        delete.tap()

        XCTAssertTrue(waitUntilGone(taskRow("Un", in: app)))
        XCTAssertTrue(waitUntilGone(taskRow("Deux", in: app)))
        XCTAssertTrue(taskRow("Trois", in: app).exists, "La tâche non choisie reste")
        XCTAssertTrue(app.buttons["tasks.options"].waitForExistence(timeout: 5), "On sort du mode de choix")
    }

    func testSelectAllThenDeleteEmptiesTheList() {
        let app = launch()
        app.tabBars.buttons["Tâches"].tap()
        addQuickTasks(["Un", "Deux"], in: app)

        app.buttons["tasks.options"].tap()
        app.buttons["tasks.select"].tap()
        app.buttons["tasks.selection.all"].tap()
        app.buttons["tasks.selection.delete"].tap()
        XCTAssertTrue(app.staticTexts["Les tâches que tu crées apparaîtront ici avec leur échéance."].waitForExistence(timeout: 5))
    }

    /// D112 : l'appui long sur une tâche ouverte propose le menu, avec Supprimer.
    func testLongPressOnAnOpenTaskOffersDelete() {
        let app = launch()
        createTask(titled: "À jeter", in: app)
        app.tabBars.buttons["Tâches"].tap()

        let row = taskRow("À jeter", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Supprimer"].waitForExistence(timeout: 5), "Le menu de l'appui long propose Supprimer")
        XCTAssertTrue(app.buttons["Terminer"].exists)
        shot("appui-long-tache")
        app.buttons["Supprimer"].tap()
        XCTAssertTrue(app.staticTexts["Les tâches que tu crées apparaîtront ici avec leur échéance."].waitForExistence(timeout: 5))
    }

    func testCalendarJumpsToAnotherYearAndMonth() {
        let app = launch()
        openCalendar(in: app)
        let month = app.buttons["calendar.month"]
        XCTAssertTrue(month.waitForExistence(timeout: 5))
        let year = Calendar.current.component(.year, from: .now)
        XCTAssertTrue(waitForLabel(of: month, toContain: String(year)))

        // Un appui sur le mois ouvre le choix du mois et de l'année.
        month.tap()
        XCTAssertTrue(app.buttons["calendar.picker.year.next"].waitForExistence(timeout: 5))
        app.buttons["calendar.picker.year.next"].tap()
        app.buttons["calendar.picker.year.next"].tap()
        app.buttons["calendar.picker.month.3"].tap()

        XCTAssertTrue(waitForLabel(of: month, toContain: String(year + 2)), "Deux ans plus tard, d'un seul geste")
        XCTAssertTrue(app.buttons["calendar.today"].waitForExistence(timeout: 5), "On peut revenir à aujourd'hui")
        let first = Calendar.current.date(from: DateComponents(year: year + 2, month: 3, day: 1)) ?? .now
        XCTAssertTrue(dayButton(first, in: app).waitForExistence(timeout: 5), "La grille montre mars")

        app.buttons["calendar.today"].tap()
        XCTAssertTrue(waitForLabel(of: month, toContain: String(year)))
    }

    func testCalendarChangesMonthAndComesBackToToday() {
        let app = launch()
        openCalendar(in: app)
        let month = app.buttons["calendar.month"]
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

// MARK: - Puces de filtre, bouton plus et mémoire de l'affichage

extension TasksTests {
    /// Des espaces et des tâches rangées dedans, pour que le filtre apparaisse.
    private func launchWithDemoData() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-demo-data"]
        app.launch()
        // Les données s'installent après le lancement : toucher un onglet avant la fin se perd.
        XCTAssertTrue(app.staticTexts["Idées pour le week-end"].waitForExistence(timeout: 15), "Les données d'exemple sont installées")
        return app
    }

    /// La liste déroulante du filtre par dossier (D70).
    private func filterMenu(in app: XCUIApplication) -> XCUIElement {
        app.buttons["tasks.filter.menu"]
    }

    /// Ce que la liste déroulante montre : « Toutes », « Sans dossier » ou le nom du dossier.
    private func currentFilter(in app: XCUIApplication) -> String {
        (filterMenu(in: app).value as? String) ?? ""
    }

    /// Ouvre la liste déroulante et choisit une ligne, par son texte (« Toutes », « Sans dossier » ou un dossier).
    private func chooseFilter(_ title: String, in app: XCUIApplication) {
        let menu = filterMenu(in: app)
        // Le filtre est la première ligne de la liste (D72) : si la liste a défilé, on remonte pour le retrouver.
        for _ in 1...4 where !menu.exists || !menu.isHittable {
            app.swipeDown()
        }
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "La liste déroulante existe")
        menu.tap()
        let item = app.buttons[title]
        XCTAssertTrue(item.waitForExistence(timeout: 5), "Le choix \(title) existe")
        item.tap()
    }

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }

    func testFolderFilterFiltersTheListAndTheNewTaskStaysInTheFolder() {
        let app = launchWithDemoData()
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(filterMenu(in: app).waitForExistence(timeout: 10), "Des tâches rangées dans des dossiers donnent une liste de choix")
        XCTAssertEqual(currentFilter(in: app), "Toutes", "Toutes est choisie au départ")
        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5))
        shot("taches-filtre")

        chooseFilter("Maison", in: app)
        XCTAssertTrue(taskRow("Renouveler l'assurance habitation", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilGone(taskRow("Appeler le dentiste", in: app)), "Une tâche d'un autre dossier disparaît")
        XCTAssertEqual(currentFilter(in: app), "Maison")
        XCTAssertFalse(taskRow("Envoyer le planning mis à jour", in: app).exists)

        // Avec un espace choisi, la tâche créée y est rangée : sinon elle disparaîtrait de la liste.
        app.buttons["Nouvelle tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
        field("task.title", in: app).typeText("Vider le garage")
        app.buttons["task.done"].tap()
        XCTAssertTrue(taskRow("Vider le garage", in: app).waitForExistence(timeout: 5), "La tâche neuve est dans le dossier choisi")

        chooseFilter("Sans dossier", in: app)
        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(taskRow("Ranger le bureau", in: app).exists)
        XCTAssertTrue(waitUntilGone(taskRow("Vider le garage", in: app)))

        chooseFilter("Toutes", in: app)
        XCTAssertTrue(taskRow("Vider le garage", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(taskRow("Envoyer le planning mis à jour", in: app).exists)
        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).exists)
    }

    func testQuickAddWithAFolderFilterKeepsTheTaskInThatFolder() {
        let app = launchWithDemoData()
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(filterMenu(in: app).waitForExistence(timeout: 10))
        chooseFilter("Maison", in: app)
        XCTAssertTrue(taskRow("Renouveler l'assurance habitation", in: app).waitForExistence(timeout: 5))

        // La tâche ajoutée à la volée reçoit le dossier choisi, sinon elle disparaîtrait de la liste filtrée.
        let quickAdd = field("tasks.quickAdd", in: app)
        reveal(quickAdd, in: app)
        quickAdd.tap()
        quickAdd.typeText("Changer l'ampoule\n")
        XCTAssertTrue(taskRow("Changer l'ampoule", in: app).waitForExistence(timeout: 5), "La tâche reste dans le dossier choisi")

        chooseFilter("Sans dossier", in: app)
        XCTAssertTrue(waitUntilGone(taskRow("Changer l'ampoule", in: app)), "Elle n'est pas dans « Sans dossier »")
        chooseFilter("Maison", in: app)
        XCTAssertTrue(taskRow("Changer l'ampoule", in: app).waitForExistence(timeout: 5))
    }

    func testManyFoldersGoInAPickerWithSearch() {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data", "-many-folders"]
        app.launch()
        app.tabBars.buttons["Tâches"].tap()

        // La liste déroulante propose tous les dossiers, plus une recherche quand ils sont nombreux.
        let menu = filterMenu(in: app)
        XCTAssertTrue(menu.waitForExistence(timeout: 15), "Beaucoup de dossiers : la liste déroulante est là")
        shot("filtre-nombreux")
        menu.tap()
        let searchEntry = app.buttons["Chercher un dossier"]
        XCTAssertTrue(searchEntry.waitForExistence(timeout: 5), "Avec beaucoup de dossiers, la recherche est proposée")
        searchEntry.tap()

        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "La feuille a une recherche")
        XCTAssertTrue(app.buttons["tasks.picker.Projet 02"].waitForExistence(timeout: 5), "Elle liste tous les dossiers")
        shot("filtre-liste")
        search.tap()
        search.typeText("jardin")
        let garden = app.buttons["tasks.picker.Jardin"]
        XCTAssertTrue(garden.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tasks.picker.Projet 02"].exists, "La recherche ne garde que les dossiers qui correspondent")
        garden.tap()

        // Le choix ferme la feuille, le dossier s'affiche sur la liste déroulante et la liste ne garde que ses tâches.
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertEqual(currentFilter(in: app), "Jardin")
        XCTAssertTrue(taskRow("Jardin, tâche 1", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntilGone(taskRow("Projet 10, tâche 1", in: app)))
    }

    func testNoFolderFilterWhenNoTaskIsInAnySpace() {
        let app = launch()
        createTask(titled: "Acheter du pain", in: app)
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Acheter du pain", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(filterMenu(in: app).exists, "Rien à choisir, donc pas de liste déroulante")
    }

    func testFolderFilterAlsoFiltersTheCalendar() {
        let app = launchWithDemoData()
        openCalendar(in: app)
        let today = dayButton(.now, in: app)
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(of: today, toContain: "2 tâches", timeout: 10), "Deux tâches ouvertes aujourd'hui")
        shot("calendrier-agenda")

        XCTAssertTrue(filterMenu(in: app).waitForExistence(timeout: 5), "Le filtre reste dans le calendrier")
        chooseFilter("Maison", in: app)
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "NOT (label CONTAINS 'tâche')"), object: today)
        XCTAssertTrue(
            XCTWaiter().wait(for: [expectation], timeout: 5) == .completed,
            "Aujourd'hui n'a aucune tâche dans le dossier choisi. Intitulé : \(today.label)"
        )
        XCTAssertFalse(taskRow("Appeler le dentiste", in: app).exists)
        XCTAssertFalse(taskRow("Envoyer le planning mis à jour", in: app).exists)

        chooseFilter("Toutes", in: app)
        XCTAssertTrue(waitForLabel(of: today, toContain: "2 tâches"), "Toutes ramène les deux tâches")
    }

    func testPlusButtonInTheCalendarCreatesATaskOnTheSelectedDay() {
        let app = launch()
        openCalendar(in: app)
        let calendar = Calendar.current
        let offset = calendar.component(.day, from: .now) <= 20 ? 3 : -3
        guard let other = calendar.date(byAdding: .day, value: offset, to: .now) else {
            return XCTFail("Un jour du même mois")
        }
        let button = dayButton(other, in: app)
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()

        app.buttons["Nouvelle tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
        field("task.title", in: app).typeText("Rendre les clés")
        app.buttons["task.done"].tap()

        XCTAssertTrue(taskRow("Rendre les clés", in: app).waitForExistence(timeout: 5), "La tâche est dans la liste du jour touché")
        XCTAssertTrue(waitForLabel(of: button, toContain: "1 tâche"), "Le jour touché annonce sa tâche, pas aujourd'hui")
        XCTAssertFalse(dayButton(.now, in: app).label.contains("tâche"), "Aujourd'hui n'a pas reçu la tâche")
    }

    func testPlusButtonOnTheListStillCreatesATaskWithoutDate() {
        let app = launch()
        openCalendar(in: app)
        app.showTasks(asCalendar: false)
        XCTAssertTrue(app.buttons["calendar.month"].waitForNonExistence(timeout: 5))

        app.buttons["Nouvelle tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
        field("task.title", in: app).typeText("Ranger les papiers")
        app.buttons["task.done"].tap()

        XCTAssertTrue(taskRow("Ranger les papiers", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(
            taskRow("Ranger les papiers", in: app).label.contains("Aujourd'hui"), "Revenu à la liste, le bouton plus ne donne plus de jour")
    }

    func testListOrCalendarChoiceIsRememberedAcrossLaunches() {
        let app = launch()
        openCalendar(in: app)
        app.terminate()

        // Relance sans effacer les données : l'affichage choisi est retrouvé.
        let again = XCUIApplication()
        again.launchArguments = []
        again.launch()
        again.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(again.buttons["calendar.month"].waitForExistence(timeout: 10), "Le calendrier est retrouvé")

        // On remet la liste pour ne rien laisser derrière soi.
        again.showTasks(asCalendar: false)
        XCTAssertTrue(again.buttons["calendar.month"].waitForNonExistence(timeout: 5))
    }

    func testDraggingATaskInTheCalendarDayListChangesItsPlace() {
        let app = launch()
        openCalendar(in: app)
        // Le bouton plus crée la tâche au jour touché, et le clavier se ferme comme pour un utilisateur.
        for title in ["Alpha", "Bravo"] {
            app.buttons["Nouvelle tâche"].tap()
            XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
            field("task.title", in: app).typeText(title)
            app.buttons["task.done"].tap()
        }
        let alpha = taskRow("Alpha", in: app)
        let bravo = taskRow("Bravo", in: app)
        XCTAssertTrue(bravo.waitForExistence(timeout: 5))
        XCTAssertLessThan(alpha.frame.minY, bravo.frame.minY, "Au départ, Alpha est avant Bravo")

        // Un appui long sur la ligne la soulève : on lâche Bravo en haut de la liste du jour.
        let top = alpha.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.05))
        bravo.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.6, thenDragTo: top)
        let moved = NSPredicate { _, _ in bravo.frame.minY < alpha.frame.minY }
        let reordered = XCTNSPredicateExpectation(predicate: moved, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [reordered], timeout: 8), .completed, "Bravo est passée devant Alpha")
    }

    /// Glisse la première tâche sur la ligne d'ajout, sous la dernière : elle passe en dernière au lieu de revenir à sa place.
    private func dragTheFirstTaskOntoTheAddRow(calendar: Bool, recurring: Bool = false) {
        let app = launch()
        let titles = calendar ? ["Alpha", "Bravo", "Charlie", "Delta"] : ["Alpha", "Bravo", "Charlie"]
        for title in titles {
            createTask(titled: title, in: app) {
                guard calendar else { return }
                flip("Échéance", in: app)
                guard recurring else { return }
                XCTAssertTrue(app.buttons["task.repeat"].waitForExistence(timeout: 10))
                app.buttons["task.repeat"].tap()
                XCTAssertTrue(app.buttons["Chaque jour"].waitForExistence(timeout: 5))
                app.buttons["Chaque jour"].tap()
            }
        }
        if calendar {
            openCalendar(in: app)
        } else {
            app.tabBars.buttons["Tâches"].tap()
        }
        for title in titles { XCTAssertTrue(taskRow(title, in: app).waitForExistence(timeout: 10), "\(title) est là") }
        // Une liste plus longue que sa fenêtre défile : la ligne d'ajout reste au bout, sous la dernière tâche.
        if calendar { app.swipeUp() }
        sleep(1)
        let quickAdd = field(calendar ? "calendar.quickAdd" : "tasks.quickAdd", in: app)
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5))
        let first = titles.first { taskRow($0, in: app).isHittable } ?? "Alpha"
        let moving = taskRow(first, in: app)
        let last = titles.last { taskRow($0, in: app).isHittable } ?? "Charlie"
        XCTAssertNotEqual(first, last)
        let above = taskRow(last, in: app)
        XCTAssertLessThan(moving.frame.minY, above.frame.minY, "Au départ, \(first) est avant \(last)")

        moving.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: quickAdd.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)))
        let moved = NSPredicate { _, _ in above.frame.minY < moving.frame.minY }
        let reordered = XCTNSPredicateExpectation(predicate: moved, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [reordered], timeout: 8), .completed, "\(first) est passée après \(last)")
    }

    func testDraggingATaskOntoTheAddRowOfTheCalendarDayListPutsItLast() {
        dragTheFirstTaskOntoTheAddRow(calendar: true)
    }

    func testDraggingARecurringTaskOntoTheAddRowOfTheCalendarDayListPutsItLast() {
        dragTheFirstTaskOntoTheAddRow(calendar: true, recurring: true)
    }

    func testDraggingATaskOntoTheAddRowOfTheTasksTabPutsItLast() {
        dragTheFirstTaskOntoTheAddRow(calendar: false)
    }

    func testDroppingATaskOnAnotherDayMovesItsDueDate() {
        let app = launch()
        openCalendar(in: app)
        app.buttons["Nouvelle tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
        field("task.title", in: app).typeText("Rendre les clés")
        app.buttons["task.done"].tap()
        let today = dayButton(.now, in: app)
        XCTAssertTrue(waitForLabel(of: today, toContain: "1 tâche"), "La tâche est d'abord aujourd'hui")

        let calendar = Calendar.current
        let offset = calendar.component(.day, from: .now) <= 20 ? 3 : -3
        guard let other = calendar.date(byAdding: .day, value: offset, to: .now) else { return XCTFail("Un jour du même mois") }
        let target = dayButton(other, in: app)
        XCTAssertTrue(target.waitForExistence(timeout: 5))

        // Un appui long soulève la ligne de la tâche, qu'on dépose sur un autre jour de la grille.
        let row = taskRow("Rendre les clés", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let drop = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: drop, withVelocity: .slow, thenHoldForDuration: 1.0)

        XCTAssertTrue(waitForLabel(of: target, toContain: "1 tâche", timeout: 8), "Le jour de dépôt annonce la tâche")
        XCTAssertFalse(today.label.contains("tâche"), "Aujourd'hui l'a perdue")
    }

    /// Une tâche qui se répète se glisse sur un autre jour comme une tâche ordinaire : la série part de ce jour.
    func testDroppingARecurringTaskOnAnotherDayMovesItsDueDate() {
        let app = launch()
        createTask(titled: "Arroser les plantes", in: app) {
            flip("Échéance", in: app)
            XCTAssertTrue(app.buttons["task.repeat"].waitForExistence(timeout: 10))
            app.buttons["task.repeat"].tap()
            XCTAssertTrue(app.buttons["Chaque semaine"].waitForExistence(timeout: 5))
            app.buttons["Chaque semaine"].tap()
        }
        openCalendar(in: app)
        let today = dayButton(.now, in: app)
        XCTAssertTrue(waitForLabel(of: today, toContain: "1 tâche"), "La tâche est d'abord aujourd'hui")

        let calendar = Calendar.current
        let offset = calendar.component(.day, from: .now) <= 20 ? 3 : -3
        guard let other = calendar.date(byAdding: .day, value: offset, to: .now) else { return XCTFail("Un jour du même mois") }
        let target = dayButton(other, in: app)
        XCTAssertTrue(target.waitForExistence(timeout: 5))

        let row = taskRow("Arroser les plantes", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        let drop = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.6, thenDragTo: drop, withVelocity: .slow, thenHoldForDuration: 1.0)

        XCTAssertTrue(waitForLabel(of: target, toContain: "1 tâche", timeout: 8), "Le jour de dépôt annonce la tâche")
        XCTAssertFalse(today.label.contains("tâche"), "Aujourd'hui l'a perdue")
    }

    /// Une tâche qui se répète se range par glissement dans la liste du jour, comme une tâche ordinaire.
    func testDraggingARecurringTaskInTheCalendarDayListChangesItsPlace() {
        let app = launch()
        for title in ["Alpha", "Bravo"] {
            createTask(titled: title, in: app) {
                flip("Échéance", in: app)
                XCTAssertTrue(app.buttons["task.repeat"].waitForExistence(timeout: 10))
                app.buttons["task.repeat"].tap()
                XCTAssertTrue(app.buttons["Chaque jour"].waitForExistence(timeout: 5))
                app.buttons["Chaque jour"].tap()
            }
        }
        openCalendar(in: app)
        let alpha = taskRow("Alpha", in: app)
        let bravo = taskRow("Bravo", in: app)
        XCTAssertTrue(bravo.waitForExistence(timeout: 5))
        XCTAssertLessThan(alpha.frame.minY, bravo.frame.minY, "Au départ, Alpha est avant Bravo")

        let top = alpha.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.05))
        bravo.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).press(forDuration: 0.6, thenDragTo: top)
        let moved = NSPredicate { _, _ in bravo.frame.minY < alpha.frame.minY }
        let reordered = XCTNSPredicateExpectation(predicate: moved, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [reordered], timeout: 8), .completed, "Bravo est passée devant Alpha")
    }

    func testFinishedTaskGoesToDoneInTheCalendarAndTheListThenComesBack() {
        let app = launch()
        openCalendar(in: app)
        let quickAdd = field("calendar.quickAdd", in: app)
        XCTAssertTrue(quickAdd.waitForExistence(timeout: 5))
        quickAdd.tap()
        quickAdd.typeText("Appeler le dentiste\n")
        XCTAssertTrue(taskRow("Appeler le dentiste", in: app).waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Terminées"].exists, "Rien n'est terminé")

        app.buttons["task.complete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Terminées"].waitForExistence(timeout: 5), "Le calendrier la range sous Terminées")
        shot("calendrier-terminee")

        app.showTasks(asCalendar: false)
        XCTAssertTrue(app.staticTexts["Terminées"].waitForExistence(timeout: 5), "La liste aussi")
        app.buttons["task.reopen"].firstMatch.tap()
        XCTAssertTrue(
            waitForLabel(of: taskRow("Appeler le dentiste", in: app), toContain: "Aujourd'hui"), "Rouverte, elle retrouve sa place du jour")
        XCTAssertFalse(app.staticTexts["Terminées"].exists)
    }

    func testCompletingARecurringTaskMovesItToTomorrow() {
        let app = launch()
        createTask(titled: "Arroser les plantes", in: app) {
            flip("Échéance", in: app)
            XCTAssertTrue(app.buttons["task.repeat"].waitForExistence(timeout: 10), "Le choix du rythme apparaît avec l'échéance")
            app.buttons["task.repeat"].tap()
            XCTAssertTrue(app.buttons["Chaque jour"].waitForExistence(timeout: 5))
            app.buttons["Chaque jour"].tap()
        }

        app.tabBars.buttons["Tâches"].tap()
        let row = taskRow("Arroser les plantes", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(waitForLabel(of: row, toContain: "Aujourd'hui"), "Elle est prévue aujourd'hui")
        XCTAssertTrue(app.images["Se répète"].exists || row.label.contains("Se répète"), "La ligne montre qu'elle se répète")

        app.buttons["task.complete"].firstMatch.tap()
        XCTAssertTrue(waitForLabel(of: taskRow("Arroser les plantes", in: app), toContain: "Demain"), "Elle revient demain")
        // La fois faite est gardée dans « Terminées », comme dans Rappels, et la série continue (D178).
        XCTAssertTrue(app.staticTexts["Terminées"].waitForExistence(timeout: 5), "La fois faite est rangée dans les terminées")
        let rows = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Arroser les plantes"))
        XCTAssertEqual(rows.count, 2, "La série, puis la fois faite")
        shot("tache-recurrente")
    }
}
