import Foundation
import Testing

@testable import MinglezyCore

/// Les graphiques de fonctions (décision D119).
@Suite("Graphiques")
struct GraphTests {
    @Test("Les écritures d'une fonction : y = …, f(x) = …, ou l'expression seule")
    func forms() throws {
        #expect(GraphFunction(text: "y = 2x + 1")?.variable == "x")
        #expect(GraphFunction(text: "f(x) = x²")?.variable == "x")
        #expect(GraphFunction(text: "g(t) = sin(t)")?.variable == "t")
        #expect(GraphFunction(text: "x² − 3")?.variable == "x")
        #expect(GraphFunction(text: "t^2")?.variable == "t", "La seule variable de l'expression")
        #expect(GraphFunction(text: "y = 5")?.variable == "x", "Une constante se trace en droite horizontale")
        #expect(try #require(GraphFunction(text: " y = 2x + 1 ")).text == "y = 2x + 1")
    }

    @Test("Ce qui n'est pas une fonction d'une variable est refusé")
    func refusals() {
        #expect(GraphFunction(text: "") == nil)
        #expect(GraphFunction(text: "y = ") == nil)
        #expect(GraphFunction(text: "y = x + z") == nil, "Deux variables")
        #expect(GraphFunction(text: "x + y") == nil)
        #expect(GraphFunction(text: "f(x) = x + t") == nil, "Une autre variable que celle de la parenthèse")
        #expect(GraphFunction(text: "y = x = 2") == nil)
        #expect(GraphFunction(text: "2x + 1 = 3") == nil, "Un côté gauche qui n'est ni un nom ni f(x)")
        #expect(GraphFunction(text: "f(2) = x") == nil)
        #expect(GraphFunction(text: "y = 2 +") == nil)
        #expect(GraphFunction(text: "des mots") == nil)
    }

    @Test("Une droite : un seul morceau de 241 points, sur -10 à 10")
    func line() throws {
        let plot = try #require(GraphFunction(text: "y = 2x + 1")?.plot())
        #expect(plot.xRange == -10...10)
        #expect(plot.segments.count == 1)
        #expect(plot.segments[0].count == 241)
        #expect(plot.segments[0].first == GraphPoint(position: -10, value: -19))
        #expect(plot.segments[0].last == GraphPoint(position: 10, value: 21))
        // Les axes montrent toute la droite, avec une marge.
        #expect(plot.yRange.lowerBound < -17 && plot.yRange.upperBound > 19)
        #expect(plot.yRange.contains(0))
    }

    @Test("Une parabole passe par son sommet, une constante garde une marge autour d'elle")
    func parabolaAndConstant() throws {
        let parabola = try #require(GraphFunction(text: "f(x) = x²")?.plot())
        #expect(parabola.segments.count == 1)
        #expect(parabola.segments[0].contains(GraphPoint(position: 0, value: 0)))
        #expect(parabola.yRange.lowerBound < 0)

        let constant = try #require(GraphFunction(text: "y = 5")?.plot())
        #expect(constant.yRange == 4...6)
    }

    @Test("Une asymptote coupe la courbe en deux morceaux, sans trait au travers")
    func asymptote() throws {
        let plot = try #require(GraphFunction(text: "y = 1 / x")?.plot())
        #expect(plot.segments.count == 2)
        #expect(plot.segments[0].allSatisfy { $0.position < 0 && $0.value < 0 })
        #expect(plot.segments[1].allSatisfy { $0.position > 0 && $0.value > 0 })
        // L'asymptote n'écrase pas le reste : on voit mieux qu'entre -1000 et 1000.
        #expect(plot.yRange.upperBound < 50)
    }

    @Test("La tangente saute d'un bord à l'autre sans les relier")
    func tangent() throws {
        let plot = try #require(GraphFunction(text: "tan(x)")?.plot())
        #expect(plot.segments.count >= 5)
        for segment in plot.segments {
            for pair in zip(segment, segment.dropFirst()) {
                #expect(abs(pair.1.value - pair.0.value) < (plot.yRange.upperBound - plot.yRange.lowerBound) * 0.8)
            }
        }
    }

    @Test("Une droite très pentue reste d'un seul morceau")
    func steepLine() throws {
        let plot = try #require(GraphFunction(text: "y = 100x")?.plot())
        #expect(plot.segments.count == 1)
    }

    @Test("Un domaine à moitié défini : le trait s'arrête là où la fonction n'existe plus")
    func halfDomain() throws {
        let root = try #require(GraphFunction(text: "y = √x")?.plot())
        #expect(root.segments.count == 1)
        #expect(root.segments[0].allSatisfy { $0.position >= 0 })
        #expect(root.segments[0].contains(GraphPoint(position: 9, value: 3)) || root.segments[0].contains { abs($0.position - 9) < 0.1 && abs($0.value - 3) < 0.05 })
    }

    @Test("Le domaine change quand le premier ne montre presque rien")
    func domainFallback() throws {
        // ln n'existe que pour x > 0 : sur -10 à 10, la moitié des points manque, on garde quand même ce domaine.
        let log = try #require(GraphFunction(text: "ln(x)")?.plot())
        #expect(log.segments.count == 1)
        // Une fonction définie loin de l'origine : 100 racines carrées plus loin.
        let far = try #require(GraphFunction(text: "√(x - 50)")?.plot())
        #expect(far.xRange == 0...100)
        #expect(far.segments[0].first?.position ?? 0 >= 50)
    }

    @Test("Une fonction qui n'existe nulle part n'a pas de courbe")
    func nowhere() {
        #expect(GraphFunction(text: "√(-1 - x²)")?.plot() == nil)
        #expect(GraphFunction(text: "1 / 0")?.plot() == nil)
    }

    @Test("Un domaine donné est respecté")
    func explicitDomain() throws {
        let plot = try #require(GraphFunction(text: "x²")?.plot(xRange: 0...2, samples: 21))
        #expect(plot.xRange == 0...2)
        #expect(plot.segments[0].count == 21)
        #expect(plot.segments[0].last == GraphPoint(position: 2, value: 4))
    }

    @Test("Le graphique s'exporte en Markdown avec sa fonction, et reste cherchable")
    func exportAndSearch() throws {
        var note = Note(title: "Maths", now: .now)
        note.setBlocks([NoteBlock(text: "Voici la droite"), NoteBlock(kind: .graph, text: "y = 2x + 1", attachmentId: UUID())])
        let markdown = NoteMarkdown.render(note) { _ in nil }
        #expect(markdown.contains("Graphique de `y = 2x + 1`"))
        #expect(note.plainText.contains("y = 2x + 1"))
        #expect(NoteBlock(kind: .graph, text: "y = x").kind.isAtomic)
        #expect(NoteBlock.Kind.graph.hasAttachmentFile == false)
        #expect(AttachmentGroup(kind: .graph) == nil, "Pas dans la liste des pièces jointes")
    }

    @Test("Un graphique s'enregistre et se relit, et un ancien lecteur le verrait comme un paragraphe")
    func coding() throws {
        let block = NoteBlock(kind: .graph, text: "f(x) = x²", attachmentId: UUID())
        let data = try JSONEncoder().encode(block)
        #expect(try JSONDecoder().decode(NoteBlock.self, from: data) == block)
        #expect(String(decoding: data, as: UTF8.self).contains("\"graph\""))
    }
}
