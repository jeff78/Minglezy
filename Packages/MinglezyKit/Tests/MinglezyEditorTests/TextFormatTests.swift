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
private func makeEngine(_ blocks: [NoteBlock] = []) -> BlockEditorEngine {
    let engine = BlockEditorEngine()
    engine.load(blocks)
    return engine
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
@Suite("Éditeur de blocs : titre, barré, couleur, alignement")
struct TextFormatTests {
    @Test("Le titre, la couleur, le barré et l'alignement sont relus à l'identique")
    func roundTrip() {
        let blocks = [
            NoteBlock(kind: .title, text: "Mon projet"),
            NoteBlock(
                text: "rouge et barré",
                spans: [
                    .init(location: 0, length: 5, color: .red),
                    .init(location: 9, length: 5, style: [.strikethrough, .bold], color: .blue),
                ],
                alignment: .center
            ),
            NoteBlock(kind: .bullet, text: "À droite", alignment: .trailing),
            NoteBlock(kind: .quote, text: "Justifié", alignment: .justified),
        ]
        #expect(makeEngine(blocks).currentBlocks() == blocks)
    }

    @Test("Un titre a une police plus grande que le sous-titre, lui-même plus grand que le titre secondaire")
    func fontSizes() throws {
        let engine = makeEngine([
            NoteBlock(kind: .title, text: "A"), NoteBlock(kind: .heading, text: "B"), NoteBlock(kind: .subheading, text: "C"),
            NoteBlock(text: "D"),
        ])
        let storage = engine.textView.textStorage
        func size(at index: Int) throws -> CGFloat { try #require(storage.attribute(.font, at: index, effectiveRange: nil) as? UIFont).pointSize }
        let sizes = try [size(at: 0), size(at: 2), size(at: 4), size(at: 6)]
        #expect(sizes[0] > sizes[1] && sizes[1] > sizes[2] && sizes[2] > sizes[3])
        // Chaque niveau se voit au premier coup d'œil : au moins quatre points d'écart entre les trois titres.
        #expect(sizes[0] - sizes[1] >= 4 && sizes[1] - sizes[2] >= 4)
    }

    @Test("Les onze couleurs s'appliquent et s'enregistrent")
    func allColors() {
        #expect(NoteBlock.TextColor.presets.count == 11)
        for color in NoteBlock.TextColor.presets {
            let engine = makeEngine([NoteBlock(text: "Texte")])
            select(1, 4, in: engine)
            engine.setTextColor(color)
            #expect(engine.currentTextColor() == color)
            #expect(engine.currentBlocks().first?.spans == [.init(location: 1, length: 4, color: color)])
        }
    }

    @Test("Une couleur libre s'applique, s'enregistre et se relit à l'identique")
    func customColor() throws {
        let color = NoteBlock.TextColor(red: 0.2, green: 0.4, blue: 0.6)
        #expect(color.rawValue == "#336699")
        #expect(!color.isPreset)
        let engine = makeEngine([NoteBlock(text: "Texte")])
        select(1, 4, in: engine)
        engine.setTextColor(color)
        #expect(engine.currentTextColor() == color)
        let blocks = engine.currentBlocks()
        #expect(blocks.first?.spans == [.init(location: 1, length: 4, color: color)])
        let data = try JSONEncoder().encode(blocks)
        #expect(try JSONDecoder().decode([NoteBlock].self, from: data) == blocks)
        #expect(makeEngine(blocks).currentBlocks() == blocks)
    }

    @Test("Passer un paragraphe en titre, puis le défaire")
    func toggleTitle() {
        let engine = makeEngine([NoteBlock(text: "Plan")])
        select(1, in: engine)
        engine.toggle(.title)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .title, text: "Plan")])
        engine.toggle(.title)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Plan")])
    }

    @Test("Entrée au bout d'un titre ouvre un paragraphe normal")
    func returnAfterTitle() {
        let engine = makeEngine([NoteBlock(kind: .title, text: "Plan")])
        moveToEnd(of: engine)
        type("\n", in: engine)
        type("Suite", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .title, text: "Plan"), NoteBlock(text: "Suite")])
    }

    @Test("Le barré s'applique, se voit et se retire")
    func strikethrough() {
        let engine = makeEngine([NoteBlock(text: "abcdef")])
        select(1, 3, in: engine)
        engine.toggleInline(.strikethrough)
        #expect(engine.currentBlocks().first?.spans == [.init(location: 1, length: 3, style: .strikethrough)])
        let storage = engine.textView.textStorage
        #expect(storage.attribute(.strikethroughStyle, at: 2, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(storage.attribute(.strikethroughStyle, at: 0, effectiveRange: nil) == nil)
        engine.toggleInline(.strikethrough)
        #expect(engine.currentBlocks() == [NoteBlock(text: "abcdef")])
    }

    @Test("Le barré d'une case cochée reste quand on retire celui du texte")
    func checkedBoxStaysStruck() {
        let engine = makeEngine([NoteBlock(kind: .checkbox, text: "Lait", isChecked: true)])
        select(1, 3, in: engine)
        engine.toggleInline(.strikethrough)
        engine.toggleInline(.strikethrough)
        let storage = engine.textView.textStorage
        #expect(storage.attribute(.strikethroughStyle, at: 2, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        #expect(engine.currentBlocks().first?.spans.isEmpty == true)
    }

    @Test("La couleur se pose sur la sélection, change, et se retire")
    func color() throws {
        let engine = makeEngine([NoteBlock(text: "un deux")])
        select(3, 4, in: engine)
        engine.setTextColor(.green)
        #expect(engine.currentBlocks().first?.spans == [.init(location: 3, length: 4, color: .green)])
        #expect(engine.currentTextColor() == .green)
        let shown = try #require(engine.textView.textStorage.attribute(.foregroundColor, at: 4, effectiveRange: nil) as? UIColor)
        let light = UITraitCollection(userInterfaceStyle: .light)
        #expect(shown.resolvedColor(with: light) == BlockStyle.uiColor(for: .green).resolvedColor(with: light))

        engine.setTextColor(.purple)
        #expect(engine.currentBlocks().first?.spans == [.init(location: 3, length: 4, color: .purple)])
        engine.setTextColor(nil)
        #expect(engine.currentBlocks() == [NoteBlock(text: "un deux")])
        let back = try #require(engine.textView.textStorage.attribute(.foregroundColor, at: 4, effectiveRange: nil) as? UIColor)
        #expect(back == UIColor.label)
    }

    @Test("La couleur se combine avec le gras, et deux couleurs voisines restent séparées")
    func colorWithBold() {
        let engine = makeEngine([NoteBlock(text: "abcdef")])
        select(0, 3, in: engine)
        engine.setTextColor(.red)
        select(3, 3, in: engine)
        engine.setTextColor(.blue)
        select(0, 6, in: engine)
        engine.toggleInline(.bold)
        #expect(
            engine.currentBlocks().first?.spans == [
                .init(location: 0, length: 3, style: .bold, color: .red),
                .init(location: 3, length: 3, style: .bold, color: .blue),
            ]
        )
        #expect(engine.currentTextColor() == nil)
    }

    @Test("Sans sélection, la couleur choisie s'applique à ce qu'on tape, puis s'arrête")
    func typingColor() {
        let engine = makeEngine([NoteBlock(text: "Un ")])
        moveToEnd(of: engine)
        engine.setTextColor(.orange)
        type("deux", in: engine)
        engine.setTextColor(nil)
        type(" trois", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Un deux trois", spans: [.init(location: 3, length: 4, color: .orange)])])
    }

    @Test("L'alignement se règle par paragraphe et se relit")
    func alignment() {
        let engine = makeEngine([NoteBlock(text: "Un"), NoteBlock(text: "Deux"), NoteBlock(text: "Trois")])
        select(0, in: engine)
        engine.setAlignment(.center)
        select(4, in: engine)
        engine.setAlignment(.trailing)
        #expect(engine.currentBlocks().map(\.alignment) == [.center, .trailing, .leading])
        #expect(engine.currentAlignment() == .trailing)
        let style = engine.textView.textStorage.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle
        #expect(style?.alignment == .center)

        select(4, in: engine)
        engine.setAlignment(.leading)
        #expect(engine.currentBlocks().map(\.alignment) == [.center, .leading, .leading])
    }

    @Test("Plusieurs paragraphes sélectionnés prennent le même alignement")
    func alignmentOnSeveralParagraphs() {
        let engine = makeEngine([NoteBlock(text: "Un"), NoteBlock(kind: .bullet, text: "Deux"), NoteBlock(text: "Trois")])
        select(0, engine.textView.textStorage.length, in: engine)
        engine.setAlignment(.justified)
        #expect(engine.currentBlocks().map(\.alignment) == [.justified, .justified, .justified])
    }

    @Test("L'alignement reste quand le genre change et à la ligne suivante")
    func alignmentSurvives() {
        let engine = makeEngine([NoteBlock(text: "Un")])
        select(1, in: engine)
        engine.setAlignment(.center)
        engine.toggle(.bullet)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .bullet, text: "Un", alignment: .center)])
        engine.toggle(.heading)
        #expect(engine.currentBlocks() == [NoteBlock(kind: .heading, text: "Un", alignment: .center)])
        engine.toggle(.heading)
        moveToEnd(of: engine)
        type("\n", in: engine)
        type("Deux", in: engine)
        #expect(engine.currentBlocks() == [NoteBlock(text: "Un", alignment: .center), NoteBlock(text: "Deux", alignment: .center)])
    }

    @Test("Entrée dans une liste centrée garde le centrage")
    func returnInCenteredList() {
        let engine = makeEngine([NoteBlock(kind: .numbered, text: "Un", alignment: .center)])
        moveToEnd(of: engine)
        type("\n", in: engine)
        type("Deux", in: engine)
        #expect(
            engine.currentBlocks() == [
                NoteBlock(kind: .numbered, text: "Un", alignment: .center),
                NoteBlock(kind: .numbered, text: "Deux", alignment: .center),
            ]
        )
    }

    @Test("Un tableau ou une image n'est pas aligné")
    func atomicBlocksIgnoreAlignment() {
        let engine = makeEngine([NoteBlock(text: "Un"), NoteBlock.table(rows: 1, columns: 1), NoteBlock(text: "Deux")])
        select(0, engine.textView.textStorage.length, in: engine)
        engine.setAlignment(.center)
        #expect(engine.currentBlocks().map(\.alignment) == [.center, .leading, .center])
    }

    @Test("Annuler remet l'alignement et la couleur d'avant")
    func undoAlignmentAndColor() throws {
        let engine = makeEngine([NoteBlock(text: "abc")])
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.addSubview(engine.textView)
        engine.textView.frame = controller.view.bounds
        defer { window.isHidden = true }
        let manager = try #require(engine.textView.undoManager)
        manager.groupsByEvent = false

        select(0, 3, in: engine)
        manager.beginUndoGrouping()
        engine.setTextColor(.red)
        manager.endUndoGrouping()
        manager.beginUndoGrouping()
        engine.setAlignment(.center)
        manager.endUndoGrouping()

        engine.undo()
        #expect(engine.currentBlocks().first?.alignment == .leading)
        #expect(engine.currentBlocks().first?.spans == [.init(location: 0, length: 3, color: .red)])
        engine.undo()
        #expect(engine.currentBlocks() == [NoteBlock(text: "abc")])
    }

    @Test("Les raccourcis clavier appliquent le gras, l'italique, le souligné et le barré")
    func shortcuts() throws {
        let engine = makeEngine([NoteBlock(text: "abcd")])
        select(0, 4, in: engine)
        engine.textView.onStyleShortcut?(.bold)
        engine.textView.onStyleShortcut?(.italic)
        engine.textView.onStyleShortcut?(.underline)
        engine.textView.onStyleShortcut?(.strikethrough)
        #expect(engine.currentBlocks().first?.spans == [.init(location: 0, length: 4, style: [.bold, .italic, .underline, .strikethrough])])
        let commands = try #require(engine.textView.keyCommands)
        let byInput = Dictionary(uniqueKeysWithValues: commands.compactMap { command in command.input.map { ($0 + (command.modifierFlags.contains(.shift) ? "+" : ""), command.title) } })
        #expect(byInput["b"] == "Gras" && byInput["i"] == "Italique" && byInput["u"] == "Souligné" && byInput["x+"] == "Barré")
    }
}

@MainActor
@Suite("Éditeur de blocs : cellules de tableau")
struct TableCellFormatTests {
    private func gridAndTable(_ block: NoteBlock) throws -> (TableGridView, TableAttachment, BlockEditorEngine) {
        let engine = makeEngine([block, NoteBlock(text: "Fin")])
        var found: TableAttachment?
        let storage = engine.textView.textStorage
        storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
            if let table = value as? TableAttachment { found = table }
        }
        let table = try #require(found)
        let grid = TableGridView(table: table)
        grid.frame = CGRect(x: 0, y: 0, width: 390, height: 300)
        grid.layoutIfNeeded()
        return (grid, table, engine)
    }

    private func cellView(_ grid: TableGridView, _ row: Int, _ column: Int) throws -> UITextView {
        func find(in view: UIView) -> UITextView? {
            if let text = view as? UITextView, text.accessibilityIdentifier == "table.cell.\(row).\(column)" { return text }
            return view.subviews.lazy.compactMap(find(in:)).first
        }
        return try #require(find(in: grid))
    }

    @Test("Les cellules sur plusieurs lignes et leur mise en forme sont relues à l'identique")
    func roundTrip() {
        let block = NoteBlock(
            kind: .table,
            cells: [["Nom", "Notes"], ["Léa", "Une ligne\nUne autre"]],
            cellSpans: [[[], []], [[.init(location: 0, length: 3, style: .bold)], [.init(location: 10, length: 8, style: .italic, color: .red)]]]
        )
        #expect(makeEngine([block]).currentBlocks().first == block)
    }

    @Test("Une note sans mise en forme dans les cellules n'écrit pas de plages")
    func noSpansWhenPlain() {
        let block = NoteBlock(kind: .table, cells: [["a", "b"]])
        #expect(makeEngine([block]).currentBlocks().first?.cellSpans.isEmpty == true)
    }

    @Test("Écrire sur deux lignes dans une cellule l'enregistre et agrandit la rangée")
    func multilineCell() throws {
        let (grid, table, engine) = try gridAndTable(NoteBlock.table(rows: 2, columns: 2))
        var heightChanges = 0
        table.onHeightChange = { heightChanges += 1 }
        let before = TableMetrics.rowHeights(for: table, available: 390)

        let view = try cellView(grid, 1, 0)
        view.text = "Première\nDeuxième\nTroisième"
        grid.textViewDidChange(view)

        #expect(table.cells[1][0] == "Première\nDeuxième\nTroisième")
        #expect(engine.currentBlocks().first?.cells[1][0] == "Première\nDeuxième\nTroisième")
        let after = TableMetrics.rowHeights(for: table, available: 390)
        #expect(after[1] > before[1])
        #expect(after[0] == before[0])
        #expect(heightChanges == 1)
        #expect(TableMetrics.height(of: after) > TableMetrics.height(of: before))
    }

    @Test("Mettre du texte de cellule en gras par le clavier l'enregistre")
    func boldInCell() throws {
        let (grid, table, engine) = try gridAndTable(NoteBlock(kind: .table, cells: [["Nom", "Âge"], ["Léa", "7"]]))
        let view = try #require(try cellView(grid, 1, 0) as? TableCellTextView)
        view.becomeFirstResponder()
        view.selectedRange = NSRange(location: 0, length: 3)
        view.onStyleShortcut?(.bold)
        #expect(table.cellSpans[1][0] == [.init(location: 0, length: 3, style: .bold)])
        #expect(engine.currentBlocks().first?.cellSpans[1][0] == [.init(location: 0, length: 3, style: .bold)])
        let font = try #require(view.textStorage.attribute(.font, at: 1, effectiveRange: nil) as? UIFont)
        #expect(font.fontDescriptor.symbolicTraits.contains(.traitBold))

        view.onStyleShortcut?(.bold)
        #expect(table.cellSpans[1][0].isEmpty)
        #expect(engine.currentBlocks().first?.cellSpans.isEmpty == true)
    }

    @Test("Les liens d'une cellule sont repérés")
    func linkInCell() throws {
        let (grid, _, _) = try gridAndTable(NoteBlock(kind: .table, cells: [["Site"], ["voir https://exemple.fr ici"]]))
        let view = try cellView(grid, 1, 0)
        let index = (view.text as NSString).range(of: "exemple").location
        #expect(view.textStorage.attribute(.link, at: index, effectiveRange: nil) != nil)
        #expect(view.textStorage.attribute(.link, at: 0, effectiveRange: nil) == nil)
    }

    @Test("Ajouter une ligne ou supprimer une colonne garde la mise en forme des autres cellules")
    func structureKeepsFormatting() throws {
        let block = NoteBlock(
            kind: .table,
            cells: [["a", "b"], ["c", "d"]],
            cellSpans: [[[], []], [[], [.init(location: 0, length: 1, style: .underline)]]]
        )
        let engine = makeEngine([block, NoteBlock(text: "Fin")])
        func current() -> TableAttachment? {
            var found: TableAttachment?
            let storage = engine.textView.textStorage
            storage.enumerateAttribute(.attachment, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
                if let table = value as? TableAttachment { found = table }
            }
            return found
        }
        engine.perform(.addRow(after: 0), on: try #require(current()))
        #expect(engine.currentBlocks().first?.cellSpans[2][1] == [.init(location: 0, length: 1, style: .underline)])
        engine.perform(.deleteColumn(0), on: try #require(current()))
        #expect(engine.currentBlocks().first?.cells == [["b"], [""], ["d"]])
        #expect(engine.currentBlocks().first?.cellSpans[2][0] == [.init(location: 0, length: 1, style: .underline)])
    }

    @Test("Tab passe à la cellule suivante")
    func tabMovesFocus() throws {
        let (grid, _, _) = try gridAndTable(NoteBlock.table(rows: 2, columns: 2))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        controller.view.addSubview(grid)
        defer { window.isHidden = true }
        let first = try #require(try cellView(grid, 0, 0) as? TableCellTextView)
        #expect(first.becomeFirstResponder())
        first.onTab?(false)
        #expect(try cellView(grid, 0, 1).isFirstResponder)
        try #require(try cellView(grid, 0, 1) as? TableCellTextView).onTab?(true)
        #expect(first.isFirstResponder)
    }
}
