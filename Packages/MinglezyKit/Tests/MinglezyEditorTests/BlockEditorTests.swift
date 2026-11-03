import MinglezyCore
import Testing
import UIKit

@testable import MinglezyEditor

/// Simule la saisie comme le ferait UIKit : le délégué peut refuser la modification,
/// sinon elle est appliquée puis signalée.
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
private func backspace(in engine: BlockEditorEngine) {
    let textView = engine.textView
    let selection = textView.selectedRange
    let range = selection.length > 0 ? selection : NSRange(location: max(0, selection.location - 1), length: selection.location > 0 ? 1 : 0)
    guard range.length > 0, engine.textView(textView, shouldChangeTextIn: range, replacementText: "") else { return }
    textView.textStorage.replaceCharacters(in: range, with: "")
    textView.selectedRange = NSRange(location: range.location, length: 0)
    engine.textViewDidChange(textView)
}

@MainActor
private func makeEngine(_ blocks: [NoteBlock] = []) -> BlockEditorEngine {
    let engine = BlockEditorEngine()
    engine.load(blocks)
    return engine
}

@MainActor
@Suite("Éditeur de blocs")
struct BlockEditorTests {
    @Test("Un contenu chargé est relu à l'identique")
    func loadAndReadBack() {
        let imageId = UUID()
        let blocks = [
            NoteBlock(kind: .heading, text: "Courses"),
            NoteBlock(kind: .paragraph, text: "Pour samedi soir"),
            NoteBlock(kind: .bullet, text: "Pain"),
            NoteBlock(kind: .checkbox, text: "Lait", isChecked: true),
            NoteBlock(kind: .checkbox, text: "Œufs"),
            NoteBlock(kind: .image, attachmentId: imageId),
            NoteBlock(kind: .paragraph, text: "Fin"),
        ]
        let engine = makeEngine(blocks)
        #expect(engine.currentBlocks() == blocks)
    }

    @Test("Une note qui finit par une image garde un paragraphe pour continuer")
    func imageLastGetsTrailingParagraph() {
        let id = UUID()
        let engine = makeEngine([NoteBlock(text: "Avant"), NoteBlock(kind: .image, attachmentId: id)])
        #expect(engine.currentBlocks().last == NoteBlock(kind: .paragraph))
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length, length: 0)
        type("Suite", in: engine)
        #expect(engine.currentBlocks().suffix(2) == [NoteBlock(kind: .image, attachmentId: id), NoteBlock(text: "Suite")])
    }

    @Test("Un éditeur vide donne un seul paragraphe vide")
    func emptyEditor() {
        let engine = makeEngine()
        #expect(engine.currentBlocks() == [NoteBlock(kind: .paragraph)])
    }

    @Test("Taper du texte l'ajoute au paragraphe")
    func typing() {
        let engine = makeEngine()
        type("Bonjour", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Bonjour")])
    }

    @Test("Entrée dans une puce crée une nouvelle puce")
    func returnInBullet() {
        let engine = makeEngine([NoteBlock(kind: .bullet, text: "Pain")])
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length, length: 0)
        type("\n", in: engine)
        type("Lait", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .bullet, text: "Pain"), NoteBlock(kind: .bullet, text: "Lait")])
    }

    @Test("Entrée sur une puce vide sort de la liste")
    func returnOnEmptyBullet() {
        let engine = makeEngine([NoteBlock(kind: .bullet, text: "Pain"), NoteBlock(kind: .bullet)])
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length, length: 0)
        type("\n", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .bullet, text: "Pain"), NoteBlock(kind: .paragraph)])
    }

    @Test("Entrée dans un intertitre crée un paragraphe normal")
    func returnInHeading() {
        let engine = makeEngine([NoteBlock(kind: .heading, text: "Titre")])
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length, length: 0)
        type("\n", in: engine)
        type("Texte", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .heading, text: "Titre"), NoteBlock(kind: .paragraph, text: "Texte")])
    }

    @Test("Entrée au milieu d'un intertitre coupe le texte")
    func returnInsideHeading() {
        let engine = makeEngine([NoteBlock(kind: .heading, text: "Bonjour monde")])
        engine.textView.selectedRange = NSRange(location: 7, length: 0)
        type("\n", in: engine)
        #expect(
            engine.currentBlocks() == [NoteBlock(kind: .heading, text: "Bonjour"), NoteBlock(kind: .paragraph, text: " monde")]
        )
    }

    @Test("Le retour arrière sur la puce la retire")
    func backspaceOnMarker() {
        let engine = makeEngine([NoteBlock(kind: .bullet, text: "Pain")])
        engine.textView.selectedRange = NSRange(location: 1, length: 0)
        backspace(in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .paragraph, text: "Pain")])
    }

    @Test("Fusionner une puce dans un paragraphe ne laisse pas de puce au milieu du texte")
    func mergingRemovesStrayMarker() {
        let engine = makeEngine([NoteBlock(text: "Avant"), NoteBlock(kind: .bullet, text: "Après")])
        // Curseur au début du second paragraphe, après la puce : on supprime le saut de ligne.
        engine.textView.selectedRange = NSRange(location: 6, length: 0)
        let range = NSRange(location: 5, length: 1)
        #expect(engine.textView(engine.textView, shouldChangeTextIn: range, replacementText: ""))
        engine.textView.textStorage.replaceCharacters(in: range, with: "")
        engine.textViewDidChange(engine.textView)
        #expect(engine.currentBlocks() == [NoteBlock(text: "AvantAprès")])
    }

    @Test("Le bouton puce transforme le paragraphe, puis le rétablit")
    func toggleBullet() {
        let engine = makeEngine([NoteBlock(text: "Pain")])
        engine.textView.selectedRange = NSRange(location: 2, length: 0)
        engine.toggle(.bullet)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .bullet, text: "Pain")])
        engine.toggle(.bullet)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .paragraph, text: "Pain")])
    }

    @Test("Passer d'une puce à une case change le genre sans perdre le texte")
    func toggleBulletToCheckbox() {
        let engine = makeEngine([NoteBlock(kind: .bullet, text: "Pain")])
        engine.textView.selectedRange = NSRange(location: 3, length: 0)
        engine.toggle(.checkbox)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .checkbox, text: "Pain")])
    }

    @Test("Le bouton agit sur tous les paragraphes sélectionnés")
    func toggleSeveralParagraphs() {
        let engine = makeEngine([NoteBlock(text: "Un"), NoteBlock(text: "Deux"), NoteBlock(text: "Trois")])
        engine.textView.selectedRange = NSRange(location: 0, length: engine.textView.textStorage.length)
        engine.toggle(.checkbox)
        #expect(
            engine.currentBlocks() == [
                NoteBlock(kind: .checkbox, text: "Un"), NoteBlock(kind: .checkbox, text: "Deux"), NoteBlock(kind: .checkbox, text: "Trois"),
            ]
        )
    }

    @Test("Un intertitre créé dans une note vide garde son genre")
    func headingOnEmptyNote() {
        let engine = makeEngine()
        engine.toggle(.heading)
        type("Titre", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .heading, text: "Titre")])
    }

    @Test("Une case se coche et se décoche")
    func checkboxToggle() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Lait")])
        engine.toggleCheckbox(atParagraphStart: 0)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .checkbox, text: "Lait", isChecked: true)])
        engine.toggleCheckbox(atParagraphStart: 0)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .checkbox, text: "Lait")])
    }

    @Test("Une image s'insère dans son propre paragraphe")
    func insertImage() {
        let engine = makeEngine([NoteBlock(text: "Avant")])
        engine.textView.selectedRange = NSRange(location: 5, length: 0)
        let id = UUID()
        engine.insertImage(id: id, image: UIImage(systemName: "photo") ?? UIImage())
        type("Après", in: engine)
        #expect(
            engine.currentBlocks() == [NoteBlock(text: "Avant"), NoteBlock(kind: .image, attachmentId: id), NoteBlock(text: "Après")]
        )
    }

    @Test("Une image insérée dans une note vide laisse un paragraphe pour continuer")
    func insertImageInEmptyNote() {
        let engine = makeEngine()
        let id = UUID()
        engine.insertImage(id: id, image: UIImage(systemName: "photo") ?? UIImage())
        type("Légende", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .image, attachmentId: id), NoteBlock(text: "Légende")])
    }

    @Test("On ne peut pas taper à côté d'une image")
    func typingNextToImageIsRefused() {
        let id = UUID()
        let engine = makeEngine([NoteBlock(kind: .image, attachmentId: id)])
        engine.textView.selectedRange = NSRange(location: 1, length: 0)
        type("x", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .image, attachmentId: id), NoteBlock(kind: .paragraph)])
    }

    @Test("Le retour arrière après une image supprime l'image")
    func backspaceAfterImage() {
        let engine = makeEngine([NoteBlock(kind: .image, attachmentId: UUID()), NoteBlock(text: "Suite")])
        engine.textView.selectedRange = NSRange(location: 2, length: 0)
        backspace(in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Suite")])
    }

    @Test("Les adresses web sont détectées comme des liens")
    func linksAreDetected() {
        let engine = makeEngine([NoteBlock(text: "Voir https://minglezy.app pour plus")])
        let link = engine.textView.textStorage.attribute(.link, at: 6, effectiveRange: nil)
        #expect(link != nil)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Voir https://minglezy.app pour plus")])
    }

    @Test("Une note de 5 000 mots reste fluide")
    func largeDocument() {
        let paragraph = Array(repeating: "mot", count: 50).joined(separator: " ")
        let blocks = (0..<100).map { index in
            NoteBlock(kind: index % 10 == 0 ? .heading : (index % 3 == 0 ? .bullet : .paragraph), text: paragraph)
        }
        let clock = ContinuousClock()

        let loadTime = clock.measure { _ = makeEngine(blocks) }
        let engine = makeEngine(blocks)
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length / 2, length: 0)
        let typeTime = clock.measure { type("a", in: engine) }
        let readTime = clock.measure { _ = engine.currentBlocks() }

        print("Chargement \(loadTime), une frappe \(typeTime), lecture \(readTime)")
        #expect(typeTime < .milliseconds(50))
        #expect(loadTime < .seconds(2))
        #expect(engine.currentBlocks().count == blocks.count)
    }
}
