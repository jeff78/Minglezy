import CoreGraphics
import Foundation

/// Reconnaît la forme qu'un trait dessiné à main levée voulait être : une ligne, un ovale, un triangle ou un rectangle
/// (décision D88). PencilKit ne redresse pas les formes au doigt, alors que l'aperçu d'AirDrop et Notes le font.
///
/// Tout est fait sur des points : aucune dépendance à l'écran, tout se teste avec des points fabriqués.
enum ShapeRecognizer {
    /// Ce que le trait est devenu : la ligne brisée de la forme propre.
    struct Recognized: Equatable {
        enum Kind: Equatable { case line, ellipse, triangle, rectangle }
        let kind: Kind
        let outline: [CGPoint]
    }

    /// Un trait plus court que cela (en points) n'est jamais une forme : un point, un trait de ponctuation.
    static let minimumLength: CGFloat = 40

    /// `points` est le trait, rééchantillonné ou non. Renvoie `nil` si le trait ne ressemble à aucune forme.
    static func recognize(_ points: [CGPoint]) -> Recognized? {
        let path = resampled(points, spacing: 3)
        guard path.count >= 8, let first = path.first, let last = path.last else { return nil }
        let length = pathLength(path)
        guard length >= minimumLength else { return nil }

        let box = boundingBox(path)
        let size = max(box.width, box.height)
        guard size > 0 else { return nil }
        let gap = distance(first, last)

        // Un trait qui ne revient pas à son début : une ligne droite, sinon rien.
        if gap > 0.25 * size { return line(path) }
        return closedShape(path, box: box, length: length)
    }

    // MARK: - Ligne

    /// Une ligne : tous les points restent à moins de 6 % de la longueur de la corde, et le trait ne fait pas demi-tour.
    private static func line(_ path: [CGPoint]) -> Recognized? {
        guard let first = path.first, let last = path.last else { return nil }
        let chord = distance(first, last)
        guard chord >= minimumLength else { return nil }
        let deviation = path.map { distanceFromLine($0, from: first, to: last) }.max() ?? 0
        guard deviation <= 0.06 * chord else { return nil }
        // Un aller-retour sur la même ligne n'est pas une ligne. La longueur se mesure sur le trait simplifié : le tremblement
        // du doigt, point par point, la gonflerait à tort.
        guard pathLength(simplify(path, epsilon: 0.04 * chord)) <= 1.25 * chord else { return nil }
        return Recognized(kind: .line, outline: [first, last])
    }

    // MARK: - Formes fermées

    private static func closedShape(_ path: [CGPoint], box: CGRect, length _: CGFloat) -> Recognized? {
        let size = max(box.width, box.height)
        // Une boucle aplatie en trait n'est pas une forme.
        guard min(box.width, box.height) >= 0.2 * size else { return nil }

        var closed = path
        if let first = path.first { closed.append(first) }
        var vertices = simplify(closed, epsilon: 0.07 * size)
        // Le dernier sommet est le premier : on ne le compte qu'une fois.
        if vertices.count > 1, let first = vertices.first, let last = vertices.last, distance(first, last) < 0.12 * size {
            vertices.removeLast()
        }

        let ellipse = ellipseOutline(in: box)
        let ellipseError = meanError(path, to: ellipse)

        if vertices.count == 3 || vertices.count == 4 {
            let polygon = vertices + [vertices[0]]
            let polygonError = meanError(path, to: polygon)
            if polygonError <= ellipseError {
                return vertices.count == 3 ? triangle(vertices) : rectangle(vertices, box: box)
            }
        }
        // Un ovale doit être assez régulier : un gribouillis fermé n'en est pas un.
        guard ellipseError <= 0.09 * size else { return nil }
        return Recognized(kind: .ellipse, outline: ellipse)
    }

    private static func triangle(_ vertices: [CGPoint]) -> Recognized {
        Recognized(kind: .triangle, outline: vertices + [vertices[0]])
    }

    /// Quatre sommets : un rectangle droit si les côtés sont presque horizontaux et verticaux, sinon le quadrilatère tel quel.
    private static func rectangle(_ vertices: [CGPoint], box: CGRect) -> Recognized {
        let tolerance = 0.18 * max(box.width, box.height)
        let corners = [
            CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
            CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY),
        ]
        // Chaque coin du rectangle doit avoir un sommet tout près.
        let isStraight = corners.allSatisfy { corner in vertices.contains { distance($0, corner) <= tolerance } }
        let result = isStraight ? corners : vertices
        return Recognized(kind: .rectangle, outline: result + [result[0]])
    }

    /// Un ovale qui remplit le rectangle du trait.
    static func ellipseOutline(in box: CGRect, steps: Int = 72) -> [CGPoint] {
        (0...steps).map { step in
            let angle = CGFloat(step) / CGFloat(steps) * 2 * .pi
            return CGPoint(x: box.midX + box.width / 2 * cos(angle), y: box.midY + box.height / 2 * sin(angle))
        }
    }

    // MARK: - Géométrie

    /// L'écart moyen des points à la forme, en points.
    private static func meanError(_ points: [CGPoint], to outline: [CGPoint]) -> CGFloat {
        guard !points.isEmpty else { return .infinity }
        let total = points.reduce(CGFloat(0)) { sum, point in sum + distanceToPolyline(point, outline) }
        return total / CGFloat(points.count)
    }

    private static func distanceToPolyline(_ point: CGPoint, _ outline: [CGPoint]) -> CGFloat {
        var best = CGFloat.infinity
        for index in 0..<max(0, outline.count - 1) {
            best = min(best, distanceToSegment(point, outline[index], outline[index + 1]))
        }
        return best
    }

    /// Douglas-Peucker : garde les sommets qui s'écartent de plus de `epsilon` de la droite qui les relie.
    static func simplify(_ points: [CGPoint], epsilon: CGFloat) -> [CGPoint] {
        guard points.count > 2, let first = points.first, let last = points.last else { return points }
        var farthest: CGFloat = 0
        var index = 0
        for candidate in 1..<(points.count - 1) {
            let value = distanceToSegment(points[candidate], first, last)
            if value > farthest {
                farthest = value
                index = candidate
            }
        }
        guard farthest > epsilon else { return [first, last] }
        let left = simplify(Array(points[...index]), epsilon: epsilon)
        let right = simplify(Array(points[index...]), epsilon: epsilon)
        return Array(left.dropLast()) + right
    }

    /// Les points rééchantillonnés tous les `spacing` points le long du trait.
    static func resampled(_ points: [CGPoint], spacing: CGFloat) -> [CGPoint] {
        guard var previous = points.first else { return [] }
        var result = [previous]
        var carried: CGFloat = 0
        for point in points.dropFirst() {
            var segment = distance(previous, point)
            guard segment > 0 else { continue }
            var origin = previous
            while carried + segment >= spacing {
                let step = spacing - carried
                let fraction = step / segment
                origin = CGPoint(x: origin.x + (point.x - origin.x) * fraction, y: origin.y + (point.y - origin.y) * fraction)
                result.append(origin)
                segment -= step
                carried = 0
            }
            carried += segment
            previous = point
        }
        if let last = points.last, let kept = result.last, distance(kept, last) > 0.5 { result.append(last) }
        return result
    }

    static func pathLength(_ points: [CGPoint]) -> CGFloat {
        zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
    }

    private static func boundingBox(_ points: [CGPoint]) -> CGRect {
        guard let first = points.first else { return .zero }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for point in points {
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private static func distance(_ first: CGPoint, _ second: CGPoint) -> CGFloat {
        hypot(first.x - second.x, first.y - second.y)
    }

    private static func distanceFromLine(_ point: CGPoint, from first: CGPoint, to second: CGPoint) -> CGFloat {
        let length = distance(first, second)
        guard length > 0 else { return distance(point, first) }
        return abs((second.x - first.x) * (first.y - point.y) - (first.x - point.x) * (second.y - first.y)) / length
    }

    private static func distanceToSegment(_ point: CGPoint, _ first: CGPoint, _ second: CGPoint) -> CGFloat {
        let deltaX = second.x - first.x
        let deltaY = second.y - first.y
        let squared = deltaX * deltaX + deltaY * deltaY
        guard squared > 0 else { return distance(point, first) }
        let along = max(0, min(1, ((point.x - first.x) * deltaX + (point.y - first.y) * deltaY) / squared))
        return distance(point, CGPoint(x: first.x + along * deltaX, y: first.y + along * deltaY))
    }
}

extension ShapeRecognizer.Recognized.Kind {
    /// Le nom de la forme, lu par VoiceOver sur la toile.
    var accessibilityName: String {
        switch self {
        case .line: String(localized: "ligne", bundle: .module, comment: "Forme reconnue sur un dessin, lue par VoiceOver")
        case .ellipse: String(localized: "ovale", bundle: .module, comment: "Forme reconnue sur un dessin, lue par VoiceOver")
        case .triangle: String(localized: "triangle", bundle: .module, comment: "Forme reconnue sur un dessin, lue par VoiceOver")
        case .rectangle: String(localized: "rectangle", bundle: .module, comment: "Forme reconnue sur un dessin, lue par VoiceOver")
        }
    }
}
