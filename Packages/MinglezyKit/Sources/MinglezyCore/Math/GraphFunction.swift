import Foundation

/// Un point d'une courbe.
public struct GraphPoint: Sendable, Equatable {
    public var position: Double
    public var value: Double
}

/// Ce qu'il faut pour dessiner une courbe : les axes et les morceaux continus de la courbe (décision D119).
public struct GraphPlot: Sendable, Equatable {
    public var xRange: ClosedRange<Double>
    public var yRange: ClosedRange<Double>
    /// Les morceaux continus. Une valeur impossible (`1/0`, `√-1`) ou un saut énorme (`1/x` près de 0) coupe la courbe en deux.
    public var segments: [[GraphPoint]]
}

/// La courbe d'une fonction d'une variable, lue dans le texte d'un bloc graphique : `y = 2x + 1`, `f(x) = x²` ou simplement `x² − 3`.
public struct GraphFunction: Sendable {
    /// Le texte du graphique tel qu'écrit, nettoyé.
    public let text: String
    /// Le nom de la variable : `x` le plus souvent, ou celui entre parenthèses (`f(t) = …`), ou la seule variable de l'expression.
    public let variable: String
    let expression: MathExpression

    /// `nil` quand le texte n'est pas une fonction qu'on sait tracer : pas d'expression, plus d'une variable, signe `=` en trop.
    public init?(text: String) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let sides = cleaned.split(separator: "=", omittingEmptySubsequences: false).map(String.init)
        guard (1...2).contains(sides.count) else { return nil }
        var declared: String?
        if sides.count == 2 {
            let left = sides[0].trimmingCharacters(in: .whitespaces)
            if NoteMath.isName(left) {
                declared = nil
            } else if let open = left.firstIndex(of: "("), left.hasSuffix(")"), NoteMath.isName(String(left[..<open])) {
                let inner = left[left.index(after: open)..<left.index(before: left.endIndex)].trimmingCharacters(in: .whitespaces)
                guard NoteMath.isName(inner) else { return nil }
                declared = inner
            } else {
                return nil
            }
        }
        guard let parsed = try? MathExpression(sides.last ?? ""), !(sides.last ?? "").trimmingCharacters(in: .whitespaces).isEmpty else {
            return nil
        }
        let free = parsed.variables
        let name: String
        if let declared {
            guard free.isSubset(of: [declared]) else { return nil }
            name = declared
        } else if free.count <= 1 {
            name = free.first ?? "x"
        } else {
            return nil
        }
        self.text = cleaned
        self.variable = name
        self.expression = parsed
    }

    /// La valeur de la fonction en `x`, `nil` hors de son domaine.
    public func value(at point: Double) -> Double? {
        expression.value(at: point, variable: variable)
    }

    /// Les domaines essayés dans l'ordre : le premier où au moins un tiers des points existent est gardé. `√x` ou `ln x` ne sont définis
    /// que d'un côté.
    private static let domains: [ClosedRange<Double>] = [-10...10, 0...20, -100...100, 0...100]

    /// La courbe sur `xRange`, ou sur un domaine choisi automatiquement. `nil` si la fonction n'existe nulle part sur ces domaines.
    public func plot(xRange: ClosedRange<Double>? = nil, samples: Int = 241) -> GraphPlot? {
        let candidates = xRange.map { [$0] } ?? Self.domains
        for domain in candidates {
            let points = sample(over: domain, count: samples)
            let defined = points.compactMap(\.value)
            guard defined.count * 3 >= points.count || xRange != nil, !defined.isEmpty else { continue }
            let yRange = Self.verticalRange(of: defined)
            return GraphPlot(xRange: domain, yRange: yRange, segments: Self.segments(points, yRange: yRange))
        }
        return nil
    }

    private func sample(over domain: ClosedRange<Double>, count: Int) -> [(position: Double, value: Double?)] {
        let steps = max(2, count) - 1
        return (0...steps).map { index in
            let position = domain.lowerBound + (domain.upperBound - domain.lowerBound) * Double(index) / Double(steps)
            // Un résultat énorme (près d'une asymptote) n'est pas une valeur utile.
            let value = value(at: position).flatMap { abs($0) < 1e12 ? $0 : nil }
            return (position, value)
        }
    }

    /// Les valeurs de y qu'on montre : de la 2e à la 98e valeur, avec une marge, pour qu'une asymptote n'écrase pas tout le reste.
    static func verticalRange(of values: [Double]) -> ClosedRange<Double> {
        let sorted = values.sorted()
        let low = sorted[Int(Double(sorted.count - 1) * 0.02)]
        let high = sorted[Int((Double(sorted.count - 1) * 0.98).rounded(.up))]
        if high - low < 1e-9 {
            return (low - 1)...(high + 1)
        }
        let margin = (high - low) * 0.1
        return (low - margin)...(high + margin)
    }

    /// Coupe la courbe là où la fonction n'existe pas et là où elle saute presque d'un bord à l'autre de l'écran entre deux points (une
    /// asymptote : `tan`, `1/x`). Une courbe très pentue mais continue (`100x`) ne saute jamais autant entre deux points voisins.
    static func segments(_ points: [(position: Double, value: Double?)], yRange: ClosedRange<Double>) -> [[GraphPoint]] {
        var result: [[GraphPoint]] = []
        var current: [GraphPoint] = []
        let span = yRange.upperBound - yRange.lowerBound
        for point in points {
            guard let value = point.value else {
                if !current.isEmpty { result.append(current) }
                current = []
                continue
            }
            if let last = current.last, abs(value - last.value) > span * 0.8 {
                result.append(current)
                current = []
            }
            current.append(GraphPoint(position: point.position, value: value))
        }
        if !current.isEmpty { result.append(current) }
        // Un point isolé ne se dessine pas.
        return result.filter { $0.count > 1 }
    }
}
