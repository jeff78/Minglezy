import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Simule la saisie comme le ferait UIKit : le délégué peut refuser la modification, sinon elle est appliquée puis signalée.
@MainActor
private func type(_ text: String, in engine: BlockEditorEngine) {
    let textView = engine.textView
    let range = textView.selectedRange
    guard engine.textView(textView, shouldChangeTextIn: range, replacementText: text) else { return }
    textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: text, attributes: textView.typingAttributes))
    textView.selectedRange = NSRange(location: range.location + (text as NSString).length, length: 0)
    engine.textViewDidChange(textView)
}

@MainActor
private func makeEngine(_ blocks: [NoteBlock]) -> BlockEditorEngine {
    let engine = BlockEditorEngine()
    engine.load(blocks)
    return engine
}

/// Place le curseur à la fin du texte, comme après avoir tapé.
@MainActor
private func caretAtEnd(of engine: BlockEditorEngine) {
    engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length, length: 0)
}

@MainActor
@Suite("Cases liées à une tâche")
struct LinkedCheckboxTests {
    private let taskId = UUID()

    @Test("Le lien survit au chargement et à la relecture")
    func linkSurvivesRoundTrip() {
        let blocks = [
            NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId),
            NoteBlock(kind: .checkbox, text: "Acheter du pain"),
        ]
        #expect(makeEngine(blocks).currentBlocks() == blocks)
    }

    @Test("Le lien s'écrit dans le JSON de la note, et une note sans lien reste inchangée")
    func linkIsStoredInTheNoteJSON() {
        let linked = NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId)
        let json = NoteContent.encode([linked])
        #expect(json.contains(taskId.uuidString))
        #expect(NoteContent.decode(json) == [linked])
        #expect(!NoteContent.encode([NoteBlock(kind: .checkbox, text: "Seule")]).contains("taskId"))
    }

    @Test("Une note d'avant le lien se lit toujours")
    func oldNotesStillDecode() {
        let json = #"[{"kind":"checkbox","text":"Lait","checked":true}]"#
        #expect(NoteContent.decode(json) == [NoteBlock(kind: .checkbox, text: "Lait", isChecked: true)])
    }

    @Test("Entrée dans une case liée crée une case ordinaire, sans copier le lien")
    func returnDoesNotCopyTheLink() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId)])
        caretAtEnd(of: engine)
        type("\n", in: engine)
        type("Suite", in: engine)
        #expect(
            engine.currentBlocks() == [
                NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId),
                NoteBlock(kind: .checkbox, text: "Suite"),
            ]
        )
    }

    @Test("Une ligne liée copiée ne garde le lien qu'une fois")
    func duplicatedLinkKeepsOnlyTheFirst() {
        let engine = makeEngine([
            NoteBlock(kind: .checkbox, text: "Première", taskId: taskId),
            NoteBlock(kind: .checkbox, text: "Copie", taskId: taskId),
        ])
        #expect(engine.currentBlocks().map(\.taskId) == [taskId, nil])
    }

    @Test("Cocher une case liée à une tâche vivante prévient l'écran, avec le nouvel état")
    func togglingReportsTheNewState() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId)])
        engine.applyLinkedTasks([taskId: false])
        var events: [(UUID, Bool)] = []
        engine.onLinkedCheckboxToggle = { events.append(($0, $1)) }

        engine.toggleCheckbox(atParagraphStart: 0)
        #expect(events.count == 1)
        #expect(events.first?.0 == taskId)
        #expect(events.first?.1 == true)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .checkbox, text: "Appeler Marie", isChecked: true, taskId: taskId)])

        engine.toggleCheckbox(atParagraphStart: 0)
        #expect(events.last?.1 == false)
    }

    @Test("Cocher une case dont la tâche n'existe pas ne prévient personne")
    func togglingWithoutALiveTaskStaysLocal() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Orpheline", taskId: taskId)])
        var calls = 0
        engine.onLinkedCheckboxToggle = { _, _ in calls += 1 }
        engine.toggleCheckbox(atParagraphStart: 0)
        #expect(calls == 0)
        #expect(engine.currentBlocks().first?.isChecked == true)
        #expect(engine.currentBlocks().first?.taskId == taskId, "Le lien reste, la tâche peut arriver plus tard")
    }

    @Test("Une tâche terminée ailleurs coche la case sans compter comme une modification de la note")
    func taskStateIsShownWithoutEditing() {
        let engine = makeEngine([
            NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId),
            NoteBlock(kind: .checkbox, text: "Ordinaire"),
        ])
        var edits = 0
        engine.onChange = { edits += 1 }

        engine.applyLinkedTasks([taskId: true])
        #expect(engine.currentBlocks().map(\.isChecked) == [true, false])
        #expect(edits == 0, "Rien n'est enregistré : la tâche fait foi")

        engine.applyLinkedTasks([taskId: false])
        #expect(engine.currentBlocks().map(\.isChecked) == [false, false])
        #expect(edits == 0)
    }

    @Test("Une case dont la tâche disparaît garde son état et devient ordinaire")
    func missingTaskKeepsTheLastState() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId)])
        engine.applyLinkedTasks([taskId: true])
        engine.applyLinkedTasks([:])
        #expect(engine.currentBlocks().first?.isChecked == true)
        var calls = 0
        engine.onLinkedCheckboxToggle = { _, _ in calls += 1 }
        engine.toggleCheckbox(atParagraphStart: 0)
        #expect(calls == 0)
    }

    @Test("Lier la case sous le curseur l'enregistre dans la note")
    func linkingTheCaretLine() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Appeler Marie")])
        var edits = 0
        engine.onChange = { edits += 1 }
        caretAtEnd(of: engine)

        #expect(engine.linkCheckboxAtCaret(to: taskId))
        #expect(engine.currentBlocks() == [NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId)])
        #expect(edits == 1, "La liaison est une modification de la note, donc enregistrée")
        #expect(engine.linkedTaskIdAtCaret() == taskId)
    }

    @Test("Lier une ligne qui n'est pas une case ne fait rien")
    func linkingAParagraphDoesNothing() {
        let engine = makeEngine([NoteBlock(kind: .paragraph, text: "Du texte"), NoteBlock(kind: .bullet, text: "Une puce")])
        caretAtEnd(of: engine)
        #expect(!engine.linkCheckboxAtCaret(to: taskId))
        engine.textView.selectedRange = NSRange(location: 2, length: 0)
        #expect(!engine.linkCheckboxAtCaret(to: taskId))
        #expect(engine.currentBlocks().allSatisfy { $0.taskId == nil })
    }

    @Test("Passer une case liée en puce ou en texte coupe le lien")
    func changingTheKindDropsTheLink() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId)])
        engine.textView.selectedRange = NSRange(location: 3, length: 0)
        engine.toggle(.bullet)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .bullet, text: "Appeler Marie")])
    }

    @Test("Le curseur annonce la tâche de la case où il se trouve")
    func caretReportsTheLinkedTask() {
        let engine = makeEngine([
            NoteBlock(kind: .checkbox, text: "Appeler Marie", taskId: taskId),
            NoteBlock(kind: .checkbox, text: "Ordinaire"),
        ])
        var latest: UUID?
        engine.onCaretLinkedTaskChange = { latest = $0 }

        engine.textView.selectedRange = NSRange(location: 3, length: 0)
        engine.reportCaretContext()
        #expect(latest == taskId)
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length, length: 0)
        engine.reportCaretContext()
        #expect(latest == nil)
    }
}
