import CoreGraphics
import Foundation
import PencilKit
import Testing

@testable import MinglezyFeatures

/// Un tremblement du doigt, toujours le même : les tests ne dépendent pas du hasard.
private func wobble(_ index: Int, amplitude: CGFloat) -> CGPoint {
    CGPoint(x: sin(Double(index) * 1.7) * amplitude, y: cos(Double(index) * 2.3) * amplitude)
}

private func jitter(_ points: [CGPoint], amplitude: CGFloat = 2) -> [CGPoint] {
    points.enumerated().map { index, point in
        let shake = wobble(index, amplitude: amplitude)
        return CGPoint(x: point.x + shake.x, y: point.y + shake.y)
    }
}

/// Des points tous les 2 points le long d'une ligne brisée, comme un doigt qui glisse.
private func trace(_ corners: [CGPoint]) -> [CGPoint] {
    ShapeRecognizer.resampled(corners, spacing: 2)
}

private func circle(center: CGPoint = CGPoint(x: 200, y: 300), radiusX: CGFloat, radiusY: CGFloat, closingGap: CGFloat = 0.12) -> [CGPoint] {
    let steps = 140
    // Le tour s'arrête un peu avant la fin, comme un doigt qui ne referme jamais tout à fait.
    let total = 2 * CGFloat.pi * (1 - closingGap / 2)
    return (0...steps).map { step in
        let angle = -CGFloat.pi / 2 + CGFloat(step) / CGFloat(steps) * total
        return CGPoint(x: center.x + radiusX * cos(angle), y: center.y + radiusY * sin(angle))
    }
}

@Suite("Reconnaissance des formes")
struct ShapeRecognizerTests {
    @Test("Un cercle tremblant devient un ovale")
    func circleBecomesEllipse() throws {
        let result = try #require(ShapeRecognizer.recognize(jitter(circle(radiusX: 100, radiusY: 100), amplitude: 3)))
        #expect(result.kind == .ellipse)
        // Le contour fermé remplit à peu près le rectangle du trait.
        let xs = result.outline.map(\.x)
        let ys = result.outline.map(\.y)
        #expect(abs((xs.max() ?? 0) - (xs.min() ?? 0) - 200) < 12)
        #expect(abs((ys.max() ?? 0) - (ys.min() ?? 0) - 200) < 12)
        #expect(result.outline.first == result.outline.last)
    }

    @Test("Un ovale allongé reste un ovale")
    func wideEllipse() throws {
        let result = try #require(ShapeRecognizer.recognize(jitter(circle(radiusX: 140, radiusY: 70), amplitude: 2)))
        #expect(result.kind == .ellipse)
    }

    @Test("Un carré aux coins arrondis par le doigt devient un rectangle droit")
    func squareBecomesRectangle() throws {
        let corners = [
            CGPoint(x: 100, y: 100), CGPoint(x: 300, y: 100), CGPoint(x: 300, y: 300), CGPoint(x: 100, y: 300), CGPoint(x: 104, y: 112),
        ]
        let result = try #require(ShapeRecognizer.recognize(jitter(trace(corners), amplitude: 2)))
        #expect(result.kind == .rectangle)
        #expect(result.outline.count == 5)
        // Les quatre côtés sont horizontaux ou verticaux.
        for (first, second) in zip(result.outline, result.outline.dropFirst()) {
            #expect(first.x == second.x || first.y == second.y)
        }
    }

    @Test("Un rectangle plus large que haut est reconnu")
    func wideRectangle() throws {
        let corners = [
            CGPoint(x: 80, y: 120), CGPoint(x: 360, y: 118), CGPoint(x: 362, y: 260), CGPoint(x: 82, y: 262), CGPoint(x: 84, y: 128),
        ]
        let result = try #require(ShapeRecognizer.recognize(jitter(trace(corners), amplitude: 2)))
        #expect(result.kind == .rectangle)
    }

    @Test("Un triangle devient un triangle")
    func triangle() throws {
        let corners = [CGPoint(x: 100, y: 300), CGPoint(x: 200, y: 110), CGPoint(x: 300, y: 300), CGPoint(x: 104, y: 292)]
        let result = try #require(ShapeRecognizer.recognize(jitter(trace(corners), amplitude: 2)))
        #expect(result.kind == .triangle)
        #expect(result.outline.count == 4)
        #expect(result.outline.first == result.outline.last)
    }

    @Test("Un trait presque droit devient une ligne, quelle que soit sa direction", arguments: [
        (CGPoint(x: 50, y: 400), CGPoint(x: 330, y: 400)),
        (CGPoint(x: 50, y: 100), CGPoint(x: 80, y: 420)),
        (CGPoint(x: 300, y: 100), CGPoint(x: 80, y: 360)),
    ])
    func lineBecomesLine(start: CGPoint, end: CGPoint) throws {
        let result = try #require(ShapeRecognizer.recognize(jitter(trace([start, end]), amplitude: 2)))
        #expect(result.kind == .line)
        #expect(result.outline.count == 2)
    }

    @Test("Ce qui ne ressemble à rien n'est pas redressé")
    func notAShape() {
        // Un arc : trop courbe pour une ligne, pas fermé.
        let arc = (0...60).map { step -> CGPoint in
            let angle = CGFloat(step) / 60 * .pi * 0.9
            return CGPoint(x: 200 + 100 * cos(angle), y: 300 - 100 * sin(angle))
        }
        #expect(ShapeRecognizer.recognize(arc) == nil)
        // Un zigzag ouvert.
        #expect(ShapeRecognizer.recognize(trace([CGPoint(x: 50, y: 100), CGPoint(x: 150, y: 250), CGPoint(x: 250, y: 100), CGPoint(x: 350, y: 250)])) == nil)
        // Un aller-retour sur la même ligne.
        #expect(ShapeRecognizer.recognize(trace([CGPoint(x: 50, y: 100), CGPoint(x: 300, y: 100), CGPoint(x: 60, y: 102)])) == nil)
        // Un trait trop court, et un simple point.
        #expect(ShapeRecognizer.recognize(trace([CGPoint(x: 50, y: 100), CGPoint(x: 70, y: 100)])) == nil)
        #expect(ShapeRecognizer.recognize([CGPoint(x: 50, y: 100)]) == nil)
        #expect(ShapeRecognizer.recognize([]) == nil)
    }

    @Test("Une boucle aplatie en trait n'est pas une forme")
    func flatLoop() {
        let flat = trace([CGPoint(x: 50, y: 100), CGPoint(x: 300, y: 104), CGPoint(x: 50, y: 108)])
        #expect(ShapeRecognizer.recognize(flat) == nil)
    }

    @Test("Un gribouillis fermé n'est pas un ovale")
    func scribble() {
        let star = [
            CGPoint(x: 200, y: 80), CGPoint(x: 240, y: 200), CGPoint(x: 340, y: 200), CGPoint(x: 260, y: 270), CGPoint(x: 290, y: 380),
            CGPoint(x: 200, y: 310), CGPoint(x: 110, y: 380), CGPoint(x: 140, y: 270), CGPoint(x: 60, y: 200), CGPoint(x: 160, y: 200),
            CGPoint(x: 200, y: 80),
        ]
        #expect(ShapeRecognizer.recognize(trace(star)) == nil)
    }

    @Test("Rééchantillonner garde les extrémités et espace les points")
    func resampling() throws {
        let points = ShapeRecognizer.resampled([CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0)], spacing: 10)
        #expect(points.count == 11)
        #expect(points.first == CGPoint(x: 0, y: 0))
        #expect(abs(try #require(points.last).x - 100) < 0.001)
        #expect(ShapeRecognizer.resampled([], spacing: 3).isEmpty)
    }

    @Test("Douglas-Peucker garde les coins et retire le reste")
    func simplifying() {
        let corner = ShapeRecognizer.simplify(trace([CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 0), CGPoint(x: 100, y: 100)]), epsilon: 3)
        #expect(corner.count == 3)
        #expect(ShapeRecognizer.simplify([CGPoint(x: 0, y: 0)], epsilon: 3).count == 1)
    }
}

@MainActor
@Suite("Redresser un trait dans la toile")
struct DrawingSnapTests {
    private func stroke(through points: [CGPoint]) -> PKStroke {
        let controlPoints = points.enumerated().map { index, location in
            PKStrokePoint(
                location: location,
                timeOffset: Double(index) * 0.01,
                size: CGSize(width: 5, height: 5),
                opacity: 1,
                force: 1,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        return PKStroke(ink: PKInk(.pen, color: .black), path: PKStrokePath(controlPoints: controlPoints, creationDate: .now))
    }

    /// Une toile qui porte un trait, sans qu'aucun redressement soit en attente.
    private func model(drawing points: [CGPoint]) -> DrawingCanvasModel {
        let model = DrawingCanvasModel(data: nil)
        model.canvasView.drawing = PKDrawing(strokes: [stroke(through: points)])
        model.canvasViewDrawingDidChange(model.canvasView)
        return model
    }

    private let shakyCircle = jitter(circle(radiusX: 100, radiusY: 100), amplitude: 3)

    @Test("Un trait terminé doigt posé est remplacé par la forme propre")
    func heldStrokeIsSnapped() throws {
        let model = model(drawing: shakyCircle)
        model.holdTracker.markEnded(held: true, at: 100)

        model.snapLastStrokeIfHeld(now: 100.2)

        #expect(model.lastSnappedShape == .ellipse)
        #expect(model.canvasView.drawing.strokes.count == 1)
        #expect(model.canvasView.accessibilityValue == "ovale")
        // Le nouveau trait est fermé : son premier et son dernier point se touchent presque.
        let points = try #require(model.canvasView.drawing.strokes.first).path.interpolatedPoints(by: .distance(3)).map(\.location)
        let first = try #require(points.first)
        let last = try #require(points.last)
        #expect(hypot(first.x - last.x, first.y - last.y) < 6)
    }

    @Test("Un trait terminé sans s'arrêter n'est pas touché")
    func quickStrokeIsKept() {
        let model = model(drawing: shakyCircle)
        let before = model.canvasView.drawing.dataRepresentation()
        model.holdTracker.markEnded(held: false, at: 100)

        model.snapLastStrokeIfHeld(now: 100.2)

        #expect(model.lastSnappedShape == nil)
        #expect(model.canvasView.drawing.dataRepresentation() == before)
    }

    @Test("Un doigt resté posé longtemps après le trait ne redresse rien")
    func staleHoldIsIgnored() {
        let model = model(drawing: shakyCircle)
        model.holdTracker.markEnded(held: true, at: 100)

        model.snapLastStrokeIfHeld(now: 105)

        #expect(model.lastSnappedShape == nil)
    }

    @Test("Un trait posé doigt immobile qui ne ressemble à rien reste tel quel")
    func nonShapeStaysEvenWhenHeld() {
        let scribble = [CGPoint(x: 50, y: 100), CGPoint(x: 150, y: 250), CGPoint(x: 250, y: 100), CGPoint(x: 350, y: 250)]
        let model = model(drawing: trace(scribble))
        let before = model.canvasView.drawing.dataRepresentation()
        model.holdTracker.markEnded(held: true, at: 100)

        model.snapLastStrokeIfHeld(now: 100.2)

        #expect(model.lastSnappedShape == nil)
        #expect(model.canvasView.drawing.dataRepresentation() == before)
    }

    @Test("Avec la gomme, rien n'est redressé")
    func eraserNeverSnaps() {
        let model = model(drawing: shakyCircle)
        model.canvasView.tool = PKEraserTool(.vector)
        model.holdTracker.markEnded(held: true, at: 100)

        model.snapLastStrokeIfHeld(now: 100.2)

        #expect(model.lastSnappedShape == nil)
    }

    @Test("Le même geste ne redresse pas deux traits")
    func holdIsConsumed() {
        let model = model(drawing: shakyCircle)
        model.holdTracker.markEnded(held: true, at: 100)
        model.snapLastStrokeIfHeld(now: 100.2)
        #expect(model.lastSnappedShape == .ellipse)

        #expect(!model.holdTracker.lastEndedHeld)
    }
}
