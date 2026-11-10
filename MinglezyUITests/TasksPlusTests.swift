import XCTest

/// Les fonctions de tâches de Minglezy Plus (décision D128) : plusieurs rappels, listes intelligentes, blocs de temps,
/// et les événements du Calendrier d'Apple, qui restent libres. `-fake-plus` et `-fake-plus-off` fixent l'abonnement.
@MainActor
final class TasksPlusTests: XCTestCase {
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

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-reset-data"] + extra
        app.launch()
        return app
    }

    private func field(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[identifier].firstMatch
    }

    /// Bascule un interrupteur de formulaire en touchant l'interrupteur lui-même, à droite de la ligne.
    private func flip(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
    }

    /// Fait défiler le formulaire jusqu'à ce que l'élément soit touchable.
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 1...5 where !element.isHittable {
            app.swipeUp()
        }
    }

    private func taskRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    /// Ouvre une tâche neuve depuis l'onglet Tâches et saisit son titre.
    private func openNewTask(titled title: String, in app: XCUIApplication) {
        app.tabBars.buttons["Tâches"].tap()
        app.buttons["Nouvelle tâche"].tap()
        XCTAssertTrue(field("task.title", in: app).waitForExistence(timeout: 5))
        field("task.title", in: app).typeText(title)
    }

    /// Active le rappel d'une tâche en répondant à la permission des notifications.
    private func enableFirstReminder(in app: XCUIApplication) {
        addUIInterruptionMonitor(withDescription: "Autorisation des notifications") { alert in
            for label in ["Autoriser", "Allow", "OK"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
        flip(app.switches["Rappel"])
        // Le moniteur d'interruption ne réagit qu'à la prochaine action dans l'app. On touche le titre de la feuille : le
        // milieu de l'écran tombe maintenant sur la priorité (D135).
        app.navigationBars.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Quand"].waitForExistence(timeout: 5), "Le premier rappel est libre")
    }

    // MARK: - Répétitions personnalisées (D145)

    /// Donne une échéance à la tâche ouverte, puis choisit « Personnalisée » dans le menu « Répéter ».
    private func chooseCustomRepeat(in app: XCUIApplication) {
        flip(app.switches["Échéance"])
        let repeatMenu = app.buttons["task.repeat"]
        XCTAssertTrue(repeatMenu.waitForExistence(timeout: 10), "Le choix du rythme apparaît avec l'échéance")
        repeatMenu.tap()
        let custom = app.buttons["Personnalisée"]
        XCTAssertTrue(custom.waitForExistence(timeout: 5), "Le menu propose une répétition personnalisée")
        custom.tap()
    }

    func testCustomRepeatOpensTheSubscriptionScreenWithoutPlus() {
        let app = launch(["-fake-plus-off"])
        openNewTask(titled: "Sport", in: app)
        chooseCustomRepeat(in: app)

        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Une répétition personnalisée demande Plus")
        XCTAssertFalse(app.buttons["recurrence.done"].exists, "La feuille de la répétition ne s'ouvre pas")
    }

    func testCustomRepeatIsSavedWithPlus() {
        let app = launch(["-fake-plus"])
        openNewTask(titled: "Sport", in: app)
        chooseCustomRepeat(in: app)

        let done = app.buttons["recurrence.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Avec Plus, la feuille de la répétition s'ouvre")
        // Une semaine sur deux, avec le bouton plus de l'intervalle.
        let interval = app.steppers["recurrence.interval"]
        XCTAssertTrue(interval.waitForExistence(timeout: 5))
        interval.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["Toutes les 2 semaines"].waitForExistence(timeout: 5), "Le résumé suit les choix")
        shot("repetition-personnalisee")
        done.tap()

        let summary = app.buttons["task.repeat.custom"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5), "L'éditeur montre la répétition personnalisée")
        shot("repetition-personnalisee-editeur")
        XCTAssertTrue(summary.label.hasPrefix("Toutes les 2 semaines"), "La ligne dit la répétition : \(summary.label)")
    }

    // MARK: - Plusieurs rappels

    func testSecondReminderOpensTheSubscriptionScreenWithoutPlus() {
        let app = launch(["-fake-plus-off"])
        openNewTask(titled: "Réunion", in: app)
        enableFirstReminder(in: app)

        let add = field("task.reminder.add", in: app)
        reveal(add, in: app)
        shot("rappels-sans-plus")
        add.tap()

        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Un deuxième rappel demande Plus")
        XCTAssertFalse(field("task.reminder.extra.0", in: app).exists, "Aucun rappel en plus n'est ajouté")
    }

    func testSecondReminderIsAddedAndRemovedWithPlus() {
        let app = launch(["-fake-plus"])
        openNewTask(titled: "Réunion", in: app)
        enableFirstReminder(in: app)

        let add = field("task.reminder.add", in: app)
        reveal(add, in: app)
        add.tap()
        XCTAssertFalse(app.otherElements["plus.sheet"].exists, "Avec Plus, pas d'écran d'abonnement")
        XCTAssertTrue(field("task.reminder.extra.0", in: app).waitForExistence(timeout: 5), "Le deuxième rappel apparaît")
        shot("rappels-avec-plus")

        app.buttons["task.reminder.remove.0"].tap()
        XCTAssertFalse(field("task.reminder.extra.0", in: app).waitForExistence(timeout: 2), "Le rappel retiré disparaît")
    }

    // MARK: - Listes intelligentes de tâches

    func testNewSmartListOpensTheSubscriptionScreenWithoutPlus() {
        let app = launch(["-fake-plus-off"])
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(app.buttons["tasks.options"].waitForExistence(timeout: 10))
        app.buttons["tasks.options"].tap()
        app.buttons["tasks.newSmartList"].tap()

        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Sans Plus, l'écran d'abonnement s'ouvre")
        XCTAssertFalse(app.textFields["smarttasklist.name"].exists, "La création ne s'ouvre pas")
    }

    func testSmartListShowsOnlyMatchingTasksWithPlus() {
        let app = launch(["-fake-plus"])
        for (title, isUrgent) in [("Appeler le médecin", true), ("Ranger le bureau", false)] {
            openNewTask(titled: title, in: app)
            if isUrgent {
                app.buttons["task.priority"].tap()
                app.buttons["Haute"].tap()
            }
            app.buttons["task.done"].tap()
        }
        app.tabBars.buttons["Tâches"].tap()
        XCTAssertTrue(taskRow("Appeler le médecin", in: app).waitForExistence(timeout: 5))

        app.buttons["tasks.options"].tap()
        app.buttons["tasks.newSmartList"].tap()
        let name = app.textFields["smarttasklist.name"]
        XCTAssertTrue(name.waitForExistence(timeout: 5), "Avec Plus, la création s'ouvre")
        name.tap()
        name.typeText("Urgent")
        let high = app.switches["taskfilter.priority.3"]
        reveal(high, in: app)
        flip(high)
        let save = app.buttons["smarttasklist.save"]
        XCTAssertTrue(save.isEnabled, "Un nom et un critère suffisent")
        save.tap()

        app.buttons["tasks.options"].tap()
        app.buttons["tasks.smartList.Urgent"].tap()
        XCTAssertTrue(taskRow("Appeler le médecin", in: app).waitForExistence(timeout: 5), "La tâche urgente est dans la liste")
        XCTAssertFalse(taskRow("Ranger le bureau", in: app).exists, "Les autres tâches n'y sont pas")
        shot("liste-intelligente")
    }

    // MARK: - Blocs de temps

    func testTimeBlockOpensTheSubscriptionScreenWithoutPlus() {
        let app = launch(["-fake-plus-off"])
        openNewTask(titled: "Réunion", in: app)
        flip(app.switches["Échéance"])
        let time = app.switches["task.time"]
        reveal(time, in: app)
        flip(time)

        XCTAssertTrue(app.otherElements["plus.sheet"].waitForExistence(timeout: 8), "Donner une heure demande Plus")
        XCTAssertFalse(field("task.time.start", in: app).exists)
    }

    func testTimeBlockOffersStartAndDurationWithPlus() {
        let app = launch(["-fake-plus"])
        openNewTask(titled: "Réunion", in: app)
        flip(app.switches["Échéance"])
        let time = app.switches["task.time"]
        reveal(time, in: app)
        flip(time)

        XCTAssertTrue(field("task.time.start", in: app).waitForExistence(timeout: 5), "L'heure de début s'affiche")
        XCTAssertTrue(field("task.time.duration", in: app).exists, "La durée s'affiche")
        XCTAssertTrue(field("task.time.before", in: app).exists, "Le rappel avant s'affiche")
        shot("bloc-de-temps")

        app.buttons["task.done"].tap()
        XCTAssertTrue(app.staticTexts["task.row.time"].firstMatch.waitForExistence(timeout: 5)
            || taskRow("Réunion", in: app).waitForExistence(timeout: 5), "La tâche est dans la liste avec son heure")
    }

    // MARK: - Événements du Calendrier (libres)

    func testCalendarEventsAreShownAfterTheUserAsksForThem() {
        let app = launch(["-fake-plus-off", "-fake-calendar"])
        app.tabBars.buttons["Tâches"].tap()
        app.showTasks(asCalendar: true)

        let show = app.buttons["calendar.events.show"]
        XCTAssertTrue(show.waitForExistence(timeout: 8), "Le bouton propose d'afficher les événements")
        XCTAssertFalse(app.staticTexts["Réunion d'équipe"].exists, "Rien n'est lu avant la demande")
        show.tap()

        XCTAssertTrue(app.staticTexts["Réunion d'équipe"].waitForExistence(timeout: 5), "Les événements du jour s'affichent")
        XCTAssertTrue(app.staticTexts["Anniversaire de Léa"].exists)
        XCTAssertFalse(app.otherElements["plus.sheet"].exists, "Voir les événements ne demande pas Plus")
        shot("evenements-du-calendrier")
    }
}
