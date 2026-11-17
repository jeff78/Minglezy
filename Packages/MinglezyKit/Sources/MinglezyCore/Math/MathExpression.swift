import Foundation

/// Ce qui peut mal tourner dans un calcul (décision D119).
public enum MathError: Error, Equatable {
    /// La ligne n'est pas un calcul : un caractère inconnu, une parenthèse oubliée, un opérateur sans nombre…
    case syntax
    case undefinedVariable(String)
    case divisionByZero
    /// Une opération hors de son domaine : racine d'un nombre négatif, logarithme de zéro…
    case domain
    case overflow
}

/// Une expression mathématique : virgule ou point décimal, espaces entre les milliers, `×` et `÷`, `%`, `²`, `√`,
/// multiplication implicite (`2x`, `3(a+b)`), variables, fonctions. Les nombres sont des `Decimal` : `0,1 + 0,2` donne `0,3`.
/// Quand la région sépare les milliers par une virgule ou un point (`1,250.5` aux États-Unis, `1.250,5` en Allemagne),
/// ce signe suivi d'exactement trois chiffres est lu comme un séparateur de milliers.
///
/// Les angles sont en radians, sauf avec le signe `°` (`sin(30°)`). Les arguments d'une fonction sont séparés par `;`
/// (`max(2;7)`), car la virgule est celle des nombres.
public struct MathExpression: Sendable {
    indirect enum Node: Sendable {
        case number(Decimal)
        case variable(String)
        case negate(Node)
        case binary(Character, Node, Node)
        case percent(Node)
        case call(String, [Node])
    }

    let root: Node

    public init(_ text: String, locale: Locale = .current) throws {
        var parser = MathParser(tokens: try MathLexer.tokens(of: text, locale: locale))
        root = try parser.parseAll()
    }

    /// Les noms de variables que l'expression utilise, constantes (`pi`, `e`) exclues.
    public var variables: Set<String> {
        var names: Set<String> = []
        Self.collect(root, into: &names)
        return names.subtracting(MathConstants.names)
    }

    private static func collect(_ node: Node, into names: inout Set<String>) {
        switch node {
        case .number: break
        case .variable(let name): names.insert(name)
        case .negate(let inner), .percent(let inner): collect(inner, into: &names)
        case .binary(_, let left, let right):
            collect(left, into: &names)
            collect(right, into: &names)
        case .call(_, let arguments): arguments.forEach { collect($0, into: &names) }
        }
    }

    /// La valeur exacte (en `Decimal`) avec ces variables.
    public func evaluate(variables: [String: Decimal] = [:]) throws -> Decimal {
        try MathEvaluator(variables: variables).value(of: root)
    }

    /// La valeur en `Double` pour `variable = x`, sans erreur : `nil` hors du domaine. Sert à tracer une courbe.
    public func value(at point: Double, variable: String, variables: [String: Decimal] = [:]) -> Double? {
        var scope = variables
        scope[variable] = Decimal(string: String(format: "%.15g", point), locale: Locale(identifier: "en_US")) ?? 0
        guard let value = try? evaluate(variables: scope), !value.isNaN else { return nil }
        return NSDecimalNumber(decimal: value).doubleValue
    }
}

enum MathConstants {
    static let names: Set<String> = ["pi", "π", "e"]
    static let values: [String: Decimal] = [
        "pi": Decimal(string: "3.14159265358979323846") ?? 3,
        "π": Decimal(string: "3.14159265358979323846") ?? 3,
        "e": Decimal(string: "2.71828182845904523536") ?? 2,
    ]
}

// MARK: - Lecture

enum MathToken: Equatable {
    case number(Decimal)
    case identifier(String)
    case symbol(Character)
}

enum MathLexer {
    private static let spaces: Set<Character> = [" ", "\u{00A0}", "\u{202F}", "\u{2009}", "\t"]

    /// Découpe le texte en jetons. Un nombre peut avoir des espaces entre ses milliers (`1 250 000`) et une virgule ou un point décimal.
    static func tokens(of text: String, locale: Locale = .current) throws -> [MathToken] {
        let grouping = locale.groupingSeparator.flatMap { $0 == "," || $0 == "." ? Character($0) : nil }
        let chars = Array(text)
        var tokens: [MathToken] = []
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if spaces.contains(char) || char.isNewline {
                index += 1
            } else if char.isASCII, char.isNumber {
                tokens.append(.number(try number(in: chars, from: &index, grouping: grouping)))
            } else if char == "," || char == ".", index + 1 < chars.count, chars[index + 1].isASCII, chars[index + 1].isNumber {
                // « ,5 » : un nombre qui commence par la virgule.
                tokens.append(.number(try number(in: chars, from: &index, grouping: nil)))
            } else if char.isLetter || char == "_" {
                var name = ""
                while index < chars.count, chars[index].isLetter || chars[index] == "_" || (chars[index].isASCII && chars[index].isNumber) {
                    name.append(chars[index])
                    index += 1
                }
                tokens.append(.identifier(name))
            } else if let symbol = normalized(char) {
                tokens.append(.symbol(symbol))
                index += 1
            } else {
                throw MathError.syntax
            }
        }
        return multiplicationSigns(in: tokens)
    }

    /// Un « x » seul, entre ce qui finit un nombre ou un nom et un nombre, est le signe de la multiplication : c'est celui qu'on
    /// tape au clavier de l'iPhone, qui n'a pas de « × » (« 12 x 3 », « loyer x 12 », D180). Ailleurs, « x » reste une variable
    /// (`2x`, `x + 1`, `2x(3)`). Entre deux nombres, l'ancienne lecture était toujours une erreur : aucun calcul qui marchait ne change.
    private static func multiplicationSigns(in tokens: [MathToken]) -> [MathToken] {
        var result = tokens
        for index in tokens.indices.dropFirst().dropLast() {
            guard case .identifier(let name) = tokens[index], name == "x" || name == "X",
                case .number = tokens[index + 1]
            else { continue }
            switch tokens[index - 1] {
            case .number, .identifier, .symbol(")"), .symbol("%"), .symbol("²"), .symbol("³"), .symbol("°"):
                result[index] = .symbol("*")
            default:
                continue
            }
        }
        return result
    }

    /// Les signes, ramenés à ceux de l'analyseur : `−` et `–` deviennent `-`, `×` et `·` deviennent `*`, `÷` devient `/`.
    private static func normalized(_ char: Character) -> Character? {
        switch char {
        case "+", "-", "*", "/", "^", "(", ")", ";", "%", "²", "³", "√", "°": char
        case "\u{2212}", "\u{2013}": "-"
        case "×", "·", "\u{22C5}": "*"
        case "÷": "/"
        default: nil
        }
    }

    /// - Parameter grouping: la virgule ou le point qui sépare les milliers dans la région, `nil` si elle utilise une espace.
    private static func number(in chars: [Character], from index: inout Int, grouping: Character?) throws -> Decimal {
        func isDigit(_ position: Int) -> Bool { position < chars.count && chars[position].isASCII && chars[position].isNumber }
        func isThousandsSpace(_ position: Int) -> Bool {
            guard position < chars.count else { return false }
            return (spaces.contains(chars[position]) && chars[position] != "\t") || chars[position] == grouping
        }
        var digits = ""
        while isDigit(index) {
            digits.append(chars[index])
            index += 1
        }
        // Des groupes de milliers : une espace puis exactement trois chiffres, après un premier groupe de un à trois chiffres.
        if (1...3).contains(digits.count) {
            while isThousandsSpace(index), isDigit(index + 1), isDigit(index + 2), isDigit(index + 3), !isDigit(index + 4) {
                digits += String(chars[(index + 1)...(index + 3)])
                index += 4
            }
        }
        var hasDecimals = false
        if index < chars.count, chars[index] == "," || chars[index] == ".", isDigit(index + 1) {
            digits.append(".")
            index += 1
            hasDecimals = true
            while isDigit(index) {
                digits.append(chars[index])
                index += 1
            }
        }
        guard !digits.isEmpty, !(digits.hasPrefix(".") && !hasDecimals) else { throw MathError.syntax }
        guard let value = Decimal(string: digits.hasPrefix(".") ? "0" + digits : digits, locale: Locale(identifier: "en_US")) else {
            throw MathError.syntax
        }
        return value
    }
}

/// L'analyseur : `somme → produit → puissance → suffixe → terme`. La multiplication implicite lie un nombre, une parenthèse fermée
/// ou une variable à ce qui suit quand c'est un nom, une parenthèse ouvrante ou une racine (`2x`, `3(a+b)`, `(a)(b)`).
struct MathParser {
    /// La profondeur de lecture au-delà de laquelle l'expression est refusée. Chaque niveau est un appel récursif : des milliers de
    /// parenthèses, de « - » ou de « √ » faisaient déborder la pile du fil principal et fermaient l'app (D180). Une parenthèse
    /// compte trois niveaux, donc une centaine de parenthèses imbriquées passent encore.
    static let maximumDepth = 300

    let tokens: [MathToken]
    var position = 0
    private var depth = 0

    init(tokens: [MathToken]) {
        self.tokens = tokens
    }

    private var current: MathToken? { position < tokens.count ? tokens[position] : nil }

    /// Entre dans un niveau d'imbrication, ou refuse l'expression si elle est trop profonde. À équilibrer par `depth -= 1`.
    private mutating func descend() throws {
        depth += 1
        guard depth <= Self.maximumDepth else { throw MathError.syntax }
    }

    mutating func parseAll() throws -> MathExpression.Node {
        guard !tokens.isEmpty else { throw MathError.syntax }
        let node = try sum()
        guard position == tokens.count else { throw MathError.syntax }
        return node
    }

    private mutating func accept(_ symbol: Character) -> Bool {
        if case .symbol(symbol)? = current {
            position += 1
            return true
        }
        return false
    }

    private mutating func sum() throws -> MathExpression.Node {
        try descend()
        defer { depth -= 1 }
        var node = try product()
        while true {
            if accept("+") {
                node = .binary("+", node, try product())
            } else if accept("-") {
                node = .binary("-", node, try product())
            } else {
                return node
            }
        }
    }

    private mutating func product() throws -> MathExpression.Node {
        var node = try unary()
        while true {
            if accept("*") {
                node = .binary("*", node, try unary())
            } else if accept("/") {
                node = .binary("/", node, try unary())
            } else if startsImplicitFactor() {
                node = .binary("*", node, try unary())
            } else {
                return node
            }
        }
    }

    /// Vrai quand le jeton suivant peut être multiplié sans signe : un nom, une parenthèse ouvrante ou une racine.
    private func startsImplicitFactor() -> Bool {
        switch current {
        case .identifier?, .symbol("(")?, .symbol("√")?: true
        default: false
        }
    }

    private mutating func unary() throws -> MathExpression.Node {
        try descend()
        defer { depth -= 1 }
        if accept("-") { return .negate(try unary()) }
        if accept("+") { return try unary() }
        return try power()
    }

    private mutating func power() throws -> MathExpression.Node {
        let base = try suffixed()
        if accept("^") {
            // Associative à droite, et le signe de l'exposant compte : 2^-1.
            return .binary("^", base, try unary())
        }
        return base
    }

    private mutating func suffixed() throws -> MathExpression.Node {
        var node = try primary()
        while true {
            if accept("%") {
                node = .percent(node)
            } else if accept("²") {
                node = .binary("^", node, .number(2))
            } else if accept("³") {
                node = .binary("^", node, .number(3))
            } else if accept("°") {
                node = .binary("*", node, .binary("/", .variable("pi"), .number(180)))
            } else {
                return node
            }
        }
    }

    private mutating func primary() throws -> MathExpression.Node {
        try descend()
        defer { depth -= 1 }
        switch current {
        case .number(let value)?:
            position += 1
            return .number(value)
        case .identifier(let name)?:
            position += 1
            if case .symbol("(")? = current, MathEvaluator.functions.contains(name.lowercased()) {
                position += 1
                var arguments = [try sum()]
                while accept(";") { arguments.append(try sum()) }
                guard accept(")") else { throw MathError.syntax }
                return .call(name.lowercased(), arguments)
            }
            return .variable(name)
        case .symbol("(")?:
            position += 1
            let inner = try sum()
            guard accept(")") else { throw MathError.syntax }
            return inner
        case .symbol("√")?:
            position += 1
            return .call("sqrt", [try suffixedOperandOfRoot()])
        default:
            throw MathError.syntax
        }
    }

    /// `√16`, `√(2+2)` : la racine s'applique au terme qui suit, sans sa puissance.
    private mutating func suffixedOperandOfRoot() throws -> MathExpression.Node {
        try primary()
    }
}

// MARK: - Calcul

struct MathEvaluator {
    let variables: [String: Decimal]

    static let functions: Set<String> = [
        "sqrt", "racine", "sin", "cos", "tan", "asin", "acos", "atan", "ln", "log", "exp", "abs", "round", "arrondi",
        "floor", "plancher", "ceil", "plafond", "max", "min",
    ]

    func value(of node: MathExpression.Node) throws -> Decimal {
        switch node {
        case .number(let value):
            return value
        case .variable(let name):
            if let value = variables[name] { return value }
            if let value = MathConstants.values[name.lowercased()] ?? MathConstants.values[name] { return value }
            throw MathError.undefinedVariable(name)
        case .negate(let inner):
            return -(try value(of: inner))
        case .percent(let inner):
            return try value(of: inner) / 100
        case .binary(let op, let left, let right):
            return try binary(op, left, right)
        case .call(let name, let arguments):
            return try call(name, try arguments.map(value(of:)))
        }
    }

    private func binary(_ op: Character, _ leftNode: MathExpression.Node, _ rightNode: MathExpression.Node) throws -> Decimal {
        let left = try value(of: leftNode)
        // « 200 + 10% » vaut 220 : un pourcentage ajouté ou retranché est un pourcentage de ce qui précède.
        if (op == "+" || op == "-"), case .percent(let inner) = rightNode {
            let part = left * (try value(of: inner)) / 100
            return try checked(op == "+" ? left + part : left - part)
        }
        let right = try value(of: rightNode)
        switch op {
        case "+": return try checked(left + right)
        case "-": return try checked(left - right)
        case "*": return try checked(left * right)
        case "/":
            guard right != 0 else { throw MathError.divisionByZero }
            return try checked(left / right)
        case "^": return try power(left, right)
        default: throw MathError.syntax
        }
    }

    private func power(_ base: Decimal, _ exponent: Decimal) throws -> Decimal {
        if exponent == exponent.rounded(), abs(exponent) <= 1_000 {
            let count = Int(truncating: NSDecimalNumber(decimal: exponent))
            if count >= 0 { return try checked(pow(base, count)) }
            guard base != 0 else { throw MathError.divisionByZero }
            return try checked(1 / pow(base, -count))
        }
        guard base >= 0 else { throw MathError.domain }
        return try fromDouble(pow(NSDecimalNumber(decimal: base).doubleValue, NSDecimalNumber(decimal: exponent).doubleValue))
    }

    /// Les fonctions d'un argument qui passent par `Double` : leur domaine, puis leur calcul.
    private typealias UnaryFunction = (domain: @Sendable (Double) -> Bool, apply: @Sendable (Double) -> Double)
    private static let unaryFunctions: [String: UnaryFunction] = [
        "sqrt": ({ $0 >= 0 }, { $0.squareRoot() }),
        "racine": ({ $0 >= 0 }, { $0.squareRoot() }),
        "sin": ({ _ in true }, { sin($0) }),
        "cos": ({ _ in true }, { cos($0) }),
        "tan": ({ _ in true }, { tan($0) }),
        "asin": ({ abs($0) <= 1 }, { asin($0) }),
        "acos": ({ abs($0) <= 1 }, { acos($0) }),
        "atan": ({ _ in true }, { atan($0) }),
        "ln": ({ $0 > 0 }, { log($0) }),
        "log": ({ $0 > 0 }, { log10($0) }),
        "exp": ({ _ in true }, { exp($0) }),
    ]

    private func call(_ name: String, _ arguments: [Decimal]) throws -> Decimal {
        if let function = Self.unaryFunctions[name] {
            guard arguments.count == 1 else { throw MathError.syntax }
            let argument = NSDecimalNumber(decimal: arguments[0]).doubleValue
            guard function.domain(argument) else { throw MathError.domain }
            return try fromDouble(function.apply(argument))
        }
        switch name {
        case "abs":
            guard arguments.count == 1 else { throw MathError.syntax }
            return abs(arguments[0])
        case "floor", "plancher": return try rounded(arguments, .down)
        case "ceil", "plafond": return try rounded(arguments, .up)
        case "round", "arrondi": return try rounded(arguments, .plain)
        case "max":
            guard let result = arguments.max() else { throw MathError.syntax }
            return result
        case "min":
            guard let result = arguments.min() else { throw MathError.syntax }
            return result
        default: throw MathError.syntax
        }
    }

    /// `round(x)` à l'entier, `round(x; 2)` à deux décimales.
    private func rounded(_ arguments: [Decimal], _ mode: NSDecimalNumber.RoundingMode) throws -> Decimal {
        guard arguments.count == 1 || arguments.count == 2 else { throw MathError.syntax }
        let digits = arguments.count == 2 ? Int(truncating: NSDecimalNumber(decimal: arguments[1])) : 0
        var input = arguments[0]
        var output = Decimal()
        NSDecimalRound(&output, &input, max(-20, min(20, digits)), mode)
        return output
    }

    /// Un résultat de fonction en `Double` ramené à 12 chiffres significatifs, pour que `sin(30°)` donne `0,5` et pas `0,49999999999`.
    private func fromDouble(_ value: Double) throws -> Decimal {
        guard value.isFinite else { throw MathError.domain }
        guard let decimal = Decimal(string: String(format: "%.12g", value), locale: Locale(identifier: "en_US")) else {
            throw MathError.overflow
        }
        return decimal
    }

    private func checked(_ value: Decimal) throws -> Decimal {
        guard !value.isNaN else { throw MathError.overflow }
        return value
    }
}

private func abs(_ value: Decimal) -> Decimal { value < 0 ? -value : value }

extension Decimal {
    fileprivate func rounded() -> Decimal {
        var input = self
        var output = Decimal()
        NSDecimalRound(&output, &input, 0, .plain)
        return output
    }
}
