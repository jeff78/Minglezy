import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Saisie caractère par caractère, comme le clavier.
@MainActor
private func typeText(_ text: String, in engine: BlockEditorEngine) {
    for character in text {
        let string = String(character)
        let textView = engine.textView
        let range = textView.selectedRange
        guard engine.textView(textView, shouldChangeTextIn: range, replacementText: string) else { continue }
        textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: string, attributes: textView.typingAttributes))
        textView.selectedRange = NSRange(location: range.location + 1, length: 0)
        engine.textViewDidChange(textView)
    }
}

@MainActor
private func makeEngineInWindow(_ blocks: [NoteBlock]) -> BlockEditorEngine {
    let engine = BlockEditorEngine()
    engine.load(blocks)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
    engine.textView.frame = window.bounds
    window.addSubview(engine.textView)
    window.makeKeyAndVisible()
    return engine
}

@MainActor
@Suite("Séquences de saisie réelles")
struct RealSequenceTests {
    @Test("Une case créée sur une ligne vide reçoit le texte tapé ensuite")
    func headingThenChecklist() {
        let engine = makeEngineInWindow([])
        engine.toggle(.heading)
        typeText("Courses\n", in: engine)
        typeText("Pour samedi soir\n", in: engine)
        engine.toggle(.checkbox)
        typeText("Pain\nLait\nŒufs", in: engine)

        #expect(
            engine.currentBlocks() == [
                NoteBlock(kind: .heading, text: "Courses"),
                NoteBlock(kind: .paragraph, text: "Pour samedi soir"),
                NoteBlock(kind: .checkbox, text: "Pain"),
                NoteBlock(kind: .checkbox, text: "Lait"),
                NoteBlock(kind: .checkbox, text: "Œufs"),
            ]
        )
    }

    @Test("Après le bouton puce sur une ligne vide, le curseur est après la puce")
    func caretIsAfterNewMarker() {
        let engine = makeEngineInWindow([NoteBlock(text: "Avant")])
        engine.textView.selectedRange = NSRange(location: 5, length: 0)
        typeText("\n", in: engine)
        engine.toggle(.bullet)
        #expect(engine.textView.selectedRange == NSRange(location: 7, length: 0))
        typeText("Pain", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Avant"), NoteBlock(kind: .bullet, text: "Pain")])
    }

    @Test("La puce prend de la place dans la mise en page")
    func markerTakesRoomInLayout() throws {
        let engine = makeEngineInWindow([NoteBlock(kind: .bullet, text: "Pain")])
        engine.textView.layoutIfNeeded()
        let manager = try #require(engine.textView.textLayoutManager)
        var textStart: CGFloat = 0
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) { fragment in
            if let line = fragment.textLineFragments.first {
                textStart = line.locationForCharacter(at: 1).x
            }
            return false
        }
        #expect(textStart >= 28)
    }

    @Test("Une image large est réduite à la largeur de la ligne")
    func imageFitsLineWidth() throws {
        let id = UUID()
        let size = CGSize(width: 1_600, height: 800)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        let engine = BlockEditorEngine(imageProvider: { _ in image })
        engine.load([NoteBlock(kind: .image, attachmentId: id), NoteBlock(text: "Suite")])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        engine.textView.frame = window.bounds
        window.addSubview(engine.textView)
        window.makeKeyAndVisible()
        engine.textView.layoutIfNeeded()

        let manager = try #require(engine.textView.textLayoutManager)
        var imageHeight: CGFloat = 0
        manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) { fragment in
            imageHeight = fragment.layoutFragmentFrame.height
            return false
        }
        // 390 de large moins 2 x 16 de marge donne 358, soit 179 de haut pour une image 2 pour 1.
        #expect(imageHeight > 170 && imageHeight < 215, "Hauteur du paragraphe image : \(imageHeight)")
    }

    @Test("Une note de 5 000 mots à l'écran reste fluide à la frappe")
    func largeDocumentOnScreen() {
        let paragraph = Array(repeating: "mot", count: 50).joined(separator: " ")
        let blocks = (0..<100).map { index in
            NoteBlock(kind: index % 10 == 0 ? .heading : (index % 3 == 0 ? .bullet : .paragraph), text: paragraph)
        }
        let clock = ContinuousClock()
        var engine: BlockEditorEngine?
        let loadTime = clock.measure {
            engine = makeEngineInWindow(blocks)
            engine?.textView.layoutIfNeeded()
        }
        guard let engine else { return }
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length / 2, length: 0)
        var worst: Duration = .zero
        for _ in 0..<30 {
            let time = clock.measure {
                typeText("a", in: engine)
                engine.textView.layoutIfNeeded()
            }
            worst = max(worst, time)
        }
        print("MESURE chargement \(loadTime), pire frappe sur 30 \(worst)")
        #expect(worst < .milliseconds(50))
    }

    @Test("Une liste de 1 000 puces et cases s'ouvre vite")
    func longListOnScreen() {
        let blocks = (0..<1_000).map { index in
            NoteBlock(kind: index % 2 == 0 ? .bullet : .checkbox, text: "Élément \(index) de la liste", isChecked: index % 4 == 1)
        }
        let clock = ContinuousClock()
        var engine: BlockEditorEngine?
        let loadTime = clock.measure {
            engine = makeEngineInWindow(blocks)
            engine?.textView.layoutIfNeeded()
        }
        print("MESURE liste de 1 000 lignes, chargement \(loadTime)")
        #expect(loadTime < .milliseconds(500))
        #expect(engine?.currentBlocks().count == 1_000)
    }
}
