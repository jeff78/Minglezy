import Foundation

/// L'écriture d'un résultat selon la région de l'iPhone : son séparateur décimal, dix décimales au plus sans zéros inutiles,
/// son séparateur de milliers à partir de 10 000, notation scientifique au-delà de 10^15 (décision D119). En France,
/// « 12 345,5 » avec une espace fine.
public enum MathFormat {
    public static func string(_ value: Decimal, locale: Locale = .current) -> String {
        let double = NSDecimalNumber(decimal: value).doubleValue
        if abs(double) >= 1e15 || (double != 0 && abs(double) < 1e-10) {
            return String(format: "%.6g", double).replacingOccurrences(of: ".", with: locale.decimalSeparator ?? ".")
        }
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 10
        formatter.usesGroupingSeparator = abs(double) >= 10_000
        formatter.roundingMode = .halfEven
        // Pas de « -0 ».
        let text = formatter.string(from: NSDecimalNumber(decimal: value)) ?? "\(value)"
        return text == "-0" ? "0" : text
    }
}

/// Les calculs d'une ligne de note : le résultat à écrire après « = » et la solution d'une équation après « → ».
public enum NoteMath {
    /// Le texte qui précède un résultat, de la forme « expression = » ou « équation → ». Renvoie le résultat à écrire, ou `nil`
    /// quand la ligne n'est pas un calcul que l'on sait faire.
    public static func result(after prefix: String, variables: [String: Decimal] = [:]) -> String? {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasSuffix("=") {
            let expression = String(trimmed.dropLast())
            guard !expression.contains("="), let value = try? MathExpression(expression).evaluate(variables: variables) else { return nil }
            return MathFormat.string(value)
        }
        if trimmed.hasSuffix("→") {
            return EquationSolver.solution(of: String(trimmed.dropLast()), variables: variables)
        }
        return nil
    }

    /// Une ligne « nom = expression » qui donne une valeur à un nom, pour les calculs qui suivent.
    public static func definition(in line: String, variables: [String: Decimal]) -> (name: String, value: Decimal)? {
        guard let equals = line.firstIndex(of: "="), line.firstIndex(of: "=") == line.lastIndex(of: "=") else { return nil }
        let name = line[..<equals].trimmingCharacters(in: .whitespaces)
        let rest = line[line.index(after: equals)...]
        guard isName(name), !MathConstants.names.contains(name), !MathEvaluator.functions.contains(name.lowercased()),
            let value = try? MathExpression(String(rest)).evaluate(variables: variables)
        else { return nil }
        return (name, value)
    }

    static func isName(_ text: String) -> Bool {
        guard let first = text.first, first.isLetter || first == "_" else { return false }
        return text.allSatisfy { $0.isLetter || $0 == "_" || ($0.isASCII && $0.isNumber) }
    }
}

/// Résout une équation à une inconnue, du premier ou du second degré : `2x + 3 = 11` donne `x = 4`.
public enum EquationSolver {
    /// Un polynôme de degré 2 au plus : `c0 + c1·x + c2·x²`.
    struct Polynomial {
        var c0 = 0.0
        var c1 = 0.0
        var c2 = 0.0

        static func constant(_ value: Double) -> Polynomial { Polynomial(c0: value) }
        var isConstant: Bool { c1 == 0 && c2 == 0 }

        static func + (left: Polynomial, right: Polynomial) -> Polynomial {
            Polynomial(c0: left.c0 + right.c0, c1: left.c1 + right.c1, c2: left.c2 + right.c2)
        }

        static prefix func - (value: Polynomial) -> Polynomial { Polynomial(c0: -value.c0, c1: -value.c1, c2: -value.c2) }

        /// `nil` au-delà du second degré.
        static func * (left: Polynomial, right: Polynomial) -> Polynomial? {
            let c3 = left.c1 * right.c2 + left.c2 * right.c1
            let c4 = left.c2 * right.c2
            guard c3 == 0, c4 == 0 else { return nil }
            return Polynomial(
                c0: left.c0 * right.c0,
                c1: left.c0 * right.c1 + left.c1 * right.c0,
                c2: left.c0 * right.c2 + left.c1 * right.c1 + left.c2 * right.c0
            )
        }
    }

    /// Le texte de la solution (`x = 4`, `x = 1 ou x = 3`), ou `nil` : pas d'équation, plus d'une inconnue, pas de solution réelle,
    /// ou une équation vraie pour toute valeur.
    public static func solution(of text: String, variables: [String: Decimal] = [:]) -> String? {
        let sides = text.split(separator: "=", omittingEmptySubsequences: false)
        guard sides.count == 2, let left = try? MathExpression(String(sides[0])), let right = try? MathExpression(String(sides[1])) else {
            return nil
        }
        let unknowns = left.variables.union(right.variables).subtracting(variables.keys)
        guard unknowns.count == 1, let name = unknowns.first,
            let lhs = polynomial(of: left.root, unknown: name, variables: variables),
            let rhs = polynomial(of: right.root, unknown: name, variables: variables)
        else { return nil }
        let difference = lhs + (-rhs)
        let epsilon = 1e-12 * max(1, abs(difference.c0), abs(difference.c1), abs(difference.c2))
        let roots: [Double]
        if abs(difference.c2) > epsilon {
            let discriminant = difference.c1 * difference.c1 - 4 * difference.c2 * difference.c0
            guard discriminant >= -epsilon else { return nil }
            let root = max(0, discriminant).squareRoot()
            roots = [(-difference.c1 - root) / (2 * difference.c2), (-difference.c1 + root) / (2 * difference.c2)]
        } else if abs(difference.c1) > epsilon {
            roots = [-difference.c0 / difference.c1]
        } else {
            return nil
        }
        var written: [String] = []
        for root in roots.sorted() {
            guard let decimal = Decimal(string: String(format: "%.12g", root), locale: Locale(identifier: "en_US")) else { return nil }
            let text = "\(name) = \(MathFormat.string(decimal))"
            if !written.contains(text) { written.append(text) }
        }
        return written.formatted(.list(type: .or))
    }

    private static func number(_ decimal: Decimal) -> Double { NSDecimalNumber(decimal: decimal).doubleValue }

    private static func polynomial(of node: MathExpression.Node, unknown: String, variables: [String: Decimal]) -> Polynomial? {
        switch node {
        case .number(let value):
            return .constant(number(value))
        case .variable(let name):
            if name == unknown { return Polynomial(c1: 1) }
            if let value = variables[name] ?? MathConstants.values[name] ?? MathConstants.values[name.lowercased()] {
                return .constant(number(value))
            }
            return nil
        case .negate(let inner):
            return polynomial(of: inner, unknown: unknown, variables: variables).map(-)
        case .percent(let inner):
            guard let value = polynomial(of: inner, unknown: unknown, variables: variables) else { return nil }
            return value * .constant(0.01)
        case .binary(let op, let leftNode, let rightNode):
            return binaryPolynomial(op, leftNode, rightNode, unknown: unknown, variables: variables)
        case .call(_, let arguments):
            // Une fonction ne se résout qu'avec des nombres : `sqrt(16) x = 8`.
            guard !arguments.contains(where: { MathExpression.contains(variable: unknown, in: $0) }),
                let value = try? MathEvaluator(variables: variables).value(of: node)
            else { return nil }
            return .constant(number(value))
        }
    }

    private static func binaryPolynomial(
        _ op: Character, _ leftNode: MathExpression.Node, _ rightNode: MathExpression.Node,
        unknown: String, variables: [String: Decimal]
    ) -> Polynomial? {
        guard let left = polynomial(of: leftNode, unknown: unknown, variables: variables) else { return nil }
        // « a + b % » : un pourcentage de ce qui précède.
        if op == "+" || op == "-", case .percent(let inner) = rightNode {
            guard let part = polynomial(of: inner, unknown: unknown, variables: variables),
                let product = left * part,
                let share = product * .constant(0.01)
            else { return nil }
            return op == "+" ? left + share : left + (-share)
        }
        guard let right = polynomial(of: rightNode, unknown: unknown, variables: variables) else { return nil }
        switch op {
        case "+": return left + right
        case "-": return left + (-right)
        case "*": return left * right
        case "/":
            guard right.isConstant, right.c0 != 0 else { return nil }
            return left * .constant(1 / right.c0)
        case "^": return power(left, right)
        default: return nil
        }
    }

    /// Une puissance de 0, 1 ou 2 : au-delà, ce n'est plus une équation du second degré.
    private static func power(_ base: Polynomial, _ exponent: Polynomial) -> Polynomial? {
        guard exponent.isConstant, exponent.c0 == exponent.c0.rounded(), (0...2).contains(exponent.c0) else { return nil }
        if exponent.c0 == 0 { return .constant(1) }
        return exponent.c0 == 1 ? base : base * base
    }
}

extension MathExpression {
    fileprivate static func contains(variable: String, in node: Node) -> Bool {
        switch node {
        case .number: false
        case .variable(let name): name == variable
        case .negate(let inner), .percent(let inner): contains(variable: variable, in: inner)
        case .binary(_, let left, let right): contains(variable: variable, in: left) || contains(variable: variable, in: right)
        case .call(_, let arguments): arguments.contains { contains(variable: variable, in: $0) }
        }
    }
}
