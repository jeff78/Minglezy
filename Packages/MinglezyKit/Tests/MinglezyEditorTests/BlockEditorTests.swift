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

    @Test("Entrée dans un sous-titre crée un paragraphe normal")
    func returnInHeading() {
        let engine = makeEngine([NoteBlock(kind: .heading, text: "Titre")])
        engine.textView.selectedRange = NSRange(location: engine.textView.textStorage.length, length: 0)
        type("\n", in: engine)
        type("Texte", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .heading, text: "Titre"), NoteBlock(kind: .paragraph, text: "Texte")])
    }

    @Test("Entrée au milieu d'un sous-titre coupe le texte")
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

    @Test("Un sous-titre créé dans une note vide garde son genre")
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

@MainActor
private func select(_ location: Int, _ length: Int = 0, in engine: BlockEditorEngine) {
    engine.textView.selectedRange = NSRange(location: location, length: length)
}

@MainActor
private func moveToEnd(of engine: BlockEditorEngine) {
    select(engine.textView.textStorage.length, in: engine)
}

@MainActor
@Suite("Éditeur de blocs : nouveaux genres")
struct RichBlockKindTests {
    @Test("Chaque nouveau genre est relu à l'identique")
    func roundTrip() {
        let blocks = [
            NoteBlock(kind: .subheading, text: "Détail"),
            NoteBlock(kind: .numbered, text: "Un"),
            NoteBlock(kind: .numbered, text: "Deux"),
            NoteBlock(kind: .quote, text: "Citation"),
            NoteBlock(kind: .monospaced, text: "let a = 1"),
            NoteBlock(kind: .table, cells: [["Nom", "Âge"], ["Léa", "7"]]),
            NoteBlock(text: "Fin"),
        ]
        #expect(makeEngine(blocks).currentBlocks() == blocks)
    }

    @Test("Un tableau en dernier est suivi d'un paragraphe où écrire")
    func tableLastGetsTrailingParagraph() {
        let engine = makeEngine([NoteBlock(text: "Avant"), NoteBlock.table()])
        #expect(engine.currentBlocks().last == NoteBlock(kind: .paragraph))
    }

    @Test("Une liste numérotée est numérotée dans l'ordre, et la numérotation recommence après un autre genre")
    func numbering() {
        let engine = makeEngine([
            NoteBlock(kind: .numbered, text: "A"), NoteBlock(kind: .numbered, text: "B"),
            NoteBlock(text: "Coupure"),
            NoteBlock(kind: .numbered, text: "C"), NoteBlock(kind: .numbered, text: "D"), NoteBlock(kind: .numbered, text: "E"),
        ])
        #expect(numbers(in: engine) == [1, 2, 1, 2, 3])
    }

    @Test("Entrée dans une liste numérotée ajoute un numéro, retirer un élément renumérote")
    func numberingFollowsEdits() {
        let engine = makeEngine([NoteBlock(kind: .numbered, text: "A"), NoteBlock(kind: .numbered, text: "B")])
        select(2, in: engine)
        type("\n", in: engine)
        type("Milieu", in: engine)
        #expect(engine.currentBlocks().map(\.text) == ["A", "Milieu", "B"])
        #expect(numbers(in: engine) == [1, 2, 3])

        // On retire « Milieu » en le repassant en paragraphe : « B » redevient le deuxième.
        select(5, in: engine)
        engine.toggle(.numbered)
        #expect(engine.currentBlocks().map(\.kind) == [.numbered, .paragraph, .numbered])
        #expect(numbers(in: engine) == [1, 1])
    }

    @Test("Entrée sur un numéro vide sort de la liste")
    func returnOnEmptyNumber() {
        let engine = makeEngine([NoteBlock(kind: .numbered, text: "A"), NoteBlock(kind: .numbered)])
        moveToEnd(of: engine)
        type("\n", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .numbered, text: "A"), NoteBlock(kind: .paragraph)])
    }

    @Test("Les boutons font passer d'un genre à l'autre sans perdre le texte")
    func switchingKinds() {
        let engine = makeEngine([NoteBlock(text: "Texte")])
        select(2, in: engine)
        for kind in [NoteBlock.Kind.subheading, .quote, .monospaced, .numbered, .bullet, .checkbox, .heading] {
            engine.toggle(kind)
            #expect(engine.currentBlocks() == [NoteBlock(kind: kind, text: "Texte")], "genre \(kind)")
        }
        engine.setKind(.paragraph)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Texte")])
    }

    @Test("Appuyer deux fois sur le même genre le retire")
    func togglingTwice() {
        let engine = makeEngine([NoteBlock(text: "Texte")])
        select(1, in: engine)
        engine.toggle(.quote)
        engine.toggle(.quote)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Texte")])
    }

    @Test("Entrée dans une citation la continue, sur une ligne vide elle en sort")
    func returnInQuote() {
        let engine = makeEngine([NoteBlock(kind: .quote, text: "Une phrase")])
        moveToEnd(of: engine)
        type("\n", in: engine)
        type("Suite", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .quote, text: "Une phrase"), NoteBlock(kind: .quote, text: "Suite")])

        type("\n", in: engine)
        type("\n", in: engine)
        type("Dehors", in: engine)
        #expect(
            engine.currentBlocks() == [
                NoteBlock(kind: .quote, text: "Une phrase"), NoteBlock(kind: .quote, text: "Suite"), NoteBlock(kind: .paragraph, text: "Dehors"),
            ]
        )
    }

    @Test("Entrée dans un bloc de texte le continue et sur une ligne vide en sort")
    func returnInMonospaced() {
        let engine = makeEngine([NoteBlock(kind: .monospaced, text: "ls")])
        moveToEnd(of: engine)
        type("\n", in: engine)
        type("cd", in: engine)
        #expect(engine.currentBlocks().map(\.kind) == [.monospaced, .monospaced])
        type("\n", in: engine)
        type("\n", in: engine)
        type("Fin", in: engine)
        #expect(engine.currentBlocks().last == NoteBlock(text: "Fin"))
    }

    @Test("Entrée dans un titre secondaire crée un paragraphe normal")
    func returnInSubheading() {
        let engine = makeEngine([NoteBlock(kind: .subheading, text: "Détail")])
        moveToEnd(of: engine)
        type("\n", in: engine)
        type("Texte", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .subheading, text: "Détail"), NoteBlock(text: "Texte")])
    }

    @Test("Le bouton agit sur plusieurs paragraphes et ne touche pas aux tableaux ni aux images")
    func severalParagraphsSkipAtomicBlocks() {
        let imageId = UUID()
        let engine = makeEngine([
            NoteBlock(text: "Un"), NoteBlock.table(rows: 1, columns: 1), NoteBlock(kind: .image, attachmentId: imageId), NoteBlock(text: "Deux"),
        ])
        select(0, engine.textView.textStorage.length, in: engine)
        engine.toggle(.quote)
        let blocks = engine.currentBlocks()
        #expect(blocks.map(\.kind) == [.quote, .table, .image, .quote])
        #expect(blocks[2].attachmentId == imageId)
    }

    private func numbers(in engine: BlockEditorEngine) -> [Int] {
        var result: [Int] = []
        let storage = engine.textView.textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
            if let marker = value as? MarkerAttachment, marker.kind == .numbered { result.append(marker.number) }
        }
        return result
    }
}

@MainActor
@Suite("Éditeur de blocs : gras, italique, souligné")
struct InlineStyleTests {
    @Test("Les plages de style sont relues à l'identique")
    func roundTrip() {
        let blocks = [
            NoteBlock(text: "un deux trois", spans: [.init(location: 3, length: 4, style: .bold), .init(location: 8, length: 5, style: [.italic, .underline])]),
            NoteBlock(kind: .bullet, text: "Pain frais", spans: [.init(location: 5, length: 5, style: .bold)]),
            NoteBlock(kind: .heading, text: "Titre", spans: [.init(location: 0, length: 2, style: .italic)]),
        ]
        #expect(makeEngine(blocks).currentBlocks() == blocks)
    }

    @Test("Le gras s'applique à la sélection, puis se retire")
    func toggleOnSelection() {
        let engine = makeEngine([NoteBlock(text: "un deux trois")])
        select(3, 4, in: engine)
        engine.toggleInline(.bold)
        #expect(engine.currentBlocks() == [NoteBlock(text: "un deux trois", spans: [.init(location: 3, length: 4, style: .bold)])])
        #expect(engine.currentInlineStyle() == .bold)
        engine.toggleInline(.bold)
        #expect(engine.currentBlocks() == [NoteBlock(text: "un deux trois")])
    }

    @Test("Les styles se cumulent et la police suit")
    func stylesStackAndFontFollows() throws {
        let engine = makeEngine([NoteBlock(text: "abcdef")])
        select(0, 6, in: engine)
        engine.toggleInline(.bold)
        engine.toggleInline(.italic)
        engine.toggleInline(.underline)
        #expect(engine.currentBlocks().first?.spans == [.init(location: 0, length: 6, style: [.bold, .italic, .underline])])
        let attributes = engine.textView.textStorage.attributes(at: 2, effectiveRange: nil)
        let font = try #require(attributes[.font] as? UIFont)
        #expect(font.fontDescriptor.symbolicTraits.contains(.traitBold))
        #expect(font.fontDescriptor.symbolicTraits.contains(.traitItalic))
        #expect(attributes[.underlineStyle] as? Int == NSUnderlineStyle.single.rawValue)

        engine.toggleInline(.underline)
        let after = engine.textView.textStorage.attributes(at: 2, effectiveRange: nil)
        #expect(after[.underlineStyle] == nil)
    }

    @Test("Une sélection en partie en gras passe d'abord entièrement en gras")
    func mixedSelectionBecomesBold() {
        let engine = makeEngine([NoteBlock(text: "abcdef", spans: [.init(location: 0, length: 2, style: .bold)])])
        select(0, 6, in: engine)
        #expect(engine.currentInlineStyle().isEmpty)
        engine.toggleInline(.bold)
        #expect(engine.currentBlocks().first?.spans == [.init(location: 0, length: 6, style: .bold)])
    }

    @Test("Sur plusieurs paragraphes, les puces et les sauts de ligne ne portent pas le style")
    func acrossParagraphs() {
        let engine = makeEngine([NoteBlock(kind: .bullet, text: "Un"), NoteBlock(kind: .bullet, text: "Deux")])
        select(0, engine.textView.textStorage.length, in: engine)
        engine.toggleInline(.italic)
        #expect(
            engine.currentBlocks() == [
                NoteBlock(kind: .bullet, text: "Un", spans: [.init(location: 0, length: 2, style: .italic)]),
                NoteBlock(kind: .bullet, text: "Deux", spans: [.init(location: 0, length: 4, style: .italic)]),
            ]
        )
    }

    @Test("Sans sélection, le style se applique à ce qu'on tape ensuite")
    func typingContinuesStyle() {
        let engine = makeEngine([NoteBlock(text: "Salut ")])
        moveToEnd(of: engine)
        engine.toggleInline(.bold)
        type("toi", in: engine)
        engine.toggleInline(.bold)
        type(" !", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Salut toi !", spans: [.init(location: 6, length: 3, style: .bold)])])
    }

    @Test("Le style reste quand le paragraphe change de genre")
    func styleSurvivesKindChange() {
        let engine = makeEngine([NoteBlock(text: "un deux", spans: [.init(location: 3, length: 4, style: .bold)])])
        select(1, in: engine)
        engine.toggle(.bullet)
        engine.toggle(.checkbox)
        engine.toggle(.heading)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .heading, text: "un deux", spans: [.init(location: 3, length: 4, style: .bold)])])
    }

    @Test("Le style ne dépasse pas sur les images et les tableaux")
    func ignoresAtomicBlocks() {
        let engine = makeEngine([NoteBlock(text: "Un"), NoteBlock.table(rows: 1, columns: 1), NoteBlock(text: "Deux")])
        select(0, engine.textView.textStorage.length, in: engine)
        engine.toggleInline(.bold)
        let blocks = engine.currentBlocks()
        #expect(blocks.map(\.kind) == [.paragraph, .table, .paragraph])
        #expect(blocks[0].spans == [.init(location: 0, length: 2, style: .bold)])
        #expect(blocks[1].spans.isEmpty)
        #expect(blocks[2].spans == [.init(location: 0, length: 4, style: .bold)])
    }

    @Test("Une plage de style hors du texte est ignorée au chargement")
    func spanBeyondText() {
        let engine = makeEngine([NoteBlock(text: "abc", spans: [.init(location: 1, length: 50, style: .bold)])])
        #expect(engine.currentBlocks() == [NoteBlock(text: "abc", spans: [.init(location: 1, length: 2, style: .bold)])])
    }
}

@MainActor
@Suite("Éditeur de blocs : tableaux")
struct TableTests {
    private func table(in engine: BlockEditorEngine) -> TableAttachment? {
        var found: TableAttachment?
        let storage = engine.textView.textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
            if let table = value as? TableAttachment { found = table }
        }
        return found
    }

    @Test("Insérer un tableau le met dans son propre paragraphe et laisse écrire en dessous")
    func insert() {
        let engine = makeEngine([NoteBlock(text: "Avant")])
        select(5, in: engine)
        engine.insertTable()
        type("Après", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Avant"), NoteBlock.table(), NoteBlock(text: "Après")])
    }

    @Test("On ne peut pas taper dans le paragraphe d'un tableau")
    func cannotTypeInTable() {
        let engine = makeEngine([NoteBlock.table(), NoteBlock(text: "Fin")])
        select(0, in: engine)
        type("x", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock.table(), NoteBlock(text: "Fin")])
    }

    @Test("Ajouter une ligne ou une colonne garde les cellules")
    func addRowAndColumn() throws {
        let engine = makeEngine([NoteBlock(kind: .table, cells: [["a", "b"], ["c", "d"]]), NoteBlock(text: "Fin")])
        var current = try #require(table(in: engine))
        engine.perform(.addRow(after: 0), on: current)
        #expect(engine.currentBlocks().first?.cells == [["a", "b"], ["", ""], ["c", "d"]])

        current = try #require(table(in: engine))
        engine.perform(.addColumn(after: 1), on: current)
        #expect(engine.currentBlocks().first?.cells == [["a", "b", ""], ["", "", ""], ["c", "d", ""]])
        #expect(engine.currentBlocks().last == NoteBlock(text: "Fin"))
    }

    @Test("Supprimer une ligne ou une colonne, jamais la dernière")
    func deleteRowAndColumn() throws {
        let engine = makeEngine([NoteBlock(kind: .table, cells: [["a", "b"], ["c", "d"]]), NoteBlock(text: "Fin")])
        engine.perform(.deleteRow(0), on: try #require(table(in: engine)))
        #expect(engine.currentBlocks().first?.cells == [["c", "d"]])
        engine.perform(.deleteRow(0), on: try #require(table(in: engine)))
        #expect(engine.currentBlocks().first?.cells == [["c", "d"]])

        engine.perform(.deleteColumn(1), on: try #require(table(in: engine)))
        #expect(engine.currentBlocks().first?.cells == [["c"]])
        engine.perform(.deleteColumn(0), on: try #require(table(in: engine)))
        #expect(engine.currentBlocks().first?.cells == [["c"]])
    }

    @Test("Supprimer le tableau retire son paragraphe")
    func deleteTable() throws {
        let engine = makeEngine([NoteBlock(text: "Avant"), NoteBlock.table(), NoteBlock(text: "Après")])
        engine.perform(.deleteTable, on: try #require(table(in: engine)))
        #expect(engine.currentBlocks() == [NoteBlock(text: "Avant"), NoteBlock(text: "Après")])
    }

    @Test("Retour arrière au début du paragraphe qui suit un tableau supprime le tableau")
    func backspaceAfterTable() {
        let engine = makeEngine([NoteBlock(text: "Avant"), NoteBlock.table(), NoteBlock(text: "Après")])
        let start = (engine.textView.textStorage.string as NSString).range(of: "Après").location
        select(start, in: engine)
        backspace(in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Avant"), NoteBlock(text: "Après")])
    }

    @Test("Modifier une cellule prévient l'écran et se retrouve dans les blocs")
    func editCell() throws {
        let engine = makeEngine([NoteBlock.table(rows: 1, columns: 2)])
        var changes = 0
        engine.onChange = { changes += 1 }
        let current = try #require(table(in: engine))
        current.cells[0][1] = "Bonjour"
        current.onCellsChange?()
        #expect(changes == 1)
        #expect(engine.currentBlocks().first?.cells == [["", "Bonjour"]])
    }
}

@MainActor
@Suite("Éditeur de blocs : annuler et rétablir")
struct UndoTests {
    /// Un éditeur dans une fenêtre, sans quoi UIKit ne tient pas d'historique d'annulation.
    private func windowedEngine(_ blocks: [NoteBlock]) -> (BlockEditorEngine, UIWindow) {
        let engine = makeEngine(blocks)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.addSubview(engine.textView)
        engine.textView.frame = controller.view.bounds
        return (engine, window)
    }

    @Test("Annuler remet le genre d'avant, rétablir le redonne")
    func undoKindChange() throws {
        let (engine, window) = windowedEngine([NoteBlock(text: "Texte")])
        defer { window.isHidden = true }
        let manager = try #require(engine.textView.undoManager)
        manager.groupsByEvent = false

        select(2, in: engine)
        manager.beginUndoGrouping()
        engine.toggle(.bullet)
        manager.endUndoGrouping()
        #expect(engine.currentBlocks() == [NoteBlock(kind: .bullet, text: "Texte")])

        engine.undo()
        #expect(engine.currentBlocks() == [NoteBlock(text: "Texte")])
        engine.redo()
        #expect(engine.currentBlocks() == [NoteBlock(kind: .bullet, text: "Texte")])
    }

    @Test("Annuler défait un gras, un tableau et une case cochée")
    func undoSeveralEdits() throws {
        let (engine, window) = windowedEngine([NoteBlock(text: "abc"), NoteBlock(kind: .checkbox, text: "Lait")])
        defer { window.isHidden = true }
        let manager = try #require(engine.textView.undoManager)
        manager.groupsByEvent = false
        func edit(_ body: () -> Void) {
            manager.beginUndoGrouping()
            body()
            manager.endUndoGrouping()
        }

        select(0, 3, in: engine)
        edit { engine.toggleInline(.bold) }
        edit { engine.toggleCheckbox(atParagraphStart: 4) }
        select(3, in: engine)
        edit { engine.insertTable(rows: 1, columns: 1) }
        #expect(engine.currentBlocks().map(\.kind) == [.paragraph, .table, .checkbox])

        engine.undo()
        #expect(engine.currentBlocks().map(\.kind) == [.paragraph, .checkbox])
        engine.undo()
        #expect(engine.currentBlocks().last?.isChecked == false)
        engine.undo()
        #expect(engine.currentBlocks().first?.spans.isEmpty == true)
        #expect(!(engine.textView.undoManager?.canUndo ?? true))

        engine.redo()
        engine.redo()
        engine.redo()
        #expect(engine.currentBlocks().map(\.kind) == [.paragraph, .table, .checkbox])
        #expect(engine.currentBlocks().first?.spans == [.init(location: 0, length: 3, style: .bold)])
        #expect(engine.currentBlocks().last?.isChecked == true)
    }

    @Test("Charger une note vide l'historique")
    func loadClearsHistory() throws {
        let (engine, window) = windowedEngine([NoteBlock(text: "Texte")])
        defer { window.isHidden = true }
        select(1, in: engine)
        engine.toggle(.quote)
        engine.load([NoteBlock(text: "Autre")])
        #expect(engine.textView.undoManager?.canUndo == false)
    }
}
