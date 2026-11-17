import Foundation
import Testing

@testable import MinglezyCore

/// Le calcul dans une note (décision D119).
@Suite("Calculateur")
struct MathTests {
    private func calc(_ text: String, _ variables: [String: Decimal] = [:]) throws -> String {
        MathFormat.string(try MathExpression(text).evaluate(variables: variables))
    }

    private func fails(_ text: String, _ error: MathError? = nil) {
        do {
            let value = try MathExpression(text).evaluate()
            Issue.record("« \(text) » aurait dû échouer, il vaut \(value)")
        } catch let thrown as MathError {
            if let error { #expect(thrown == error, "« \(text) »") }
        } catch {
            Issue.record("erreur inattendue pour « \(text) » : \(error)")
        }
    }

    @Test("Les quatre opérations et leurs priorités")
    func basics() throws {
        #expect(try calc("12 × 3") == "36")
        #expect(try calc("2 + 3 × 4") == "14")
        #expect(try calc("(2 + 3) × 4") == "20")
        #expect(try calc("100 / 8") == "12,5")
        #expect(try calc("100 ÷ 8 ÷ 5") == "2,5")
        #expect(try calc("10 − 2 − 3") == "5", "L'opérateur est associatif à gauche")
        #expect(try calc("2 * 3") == "6")
        #expect(try calc("2 · 3") == "6")
    }

    @Test("Les nombres s'écrivent à la française : virgule, point, espaces entre les milliers")
    func numbers() throws {
        #expect(try calc("1,5 + 2,25") == "3,75")
        #expect(try calc("1.5 + 2.25") == "3,75")
        #expect(try calc(",5 × 4") == "2")
        #expect(try calc("1 250 000 + 1") == "1\u{202F}250\u{202F}001")
        #expect(try calc("1\u{202F}250 + 1") == "1251")
        #expect(try calc("12 345,5 × 2") == "24\u{202F}691")
        #expect(MathFormat.string(10_200) == "10\u{202F}200")
        #expect(MathFormat.string(9_999) == "9999", "Pas d'espace sous 10 000")
        #expect(MathFormat.string(Decimal(string: "0.5") ?? 0) == "0,5")
    }

    @Test("Les décimaux sont exacts : 0,1 + 0,2 vaut 0,3")
    func exactness() throws {
        #expect(try calc("0,1 + 0,2") == "0,3")
        #expect(try calc("0,1 × 3") == "0,3")
        #expect(try calc("1 / 3") == "0,3333333333")
        #expect(try calc("2 / 3") == "0,6666666667")
        #expect(try calc("19,99 × 3") == "59,97")
    }

    @Test("Moins unaire, puissances, racines")
    func unaryAndPowers() throws {
        #expect(try calc("-3 + 5") == "2")
        #expect(try calc("5 − -3") == "8")
        #expect(try calc("-2^2") == "-4", "Le moins se applique après la puissance")
        #expect(try calc("2^3^2") == "512", "La puissance est associative à droite")
        #expect(try calc("2^-1") == "0,5")
        #expect(try calc("3²") == "9")
        #expect(try calc("2³") == "8")
        #expect(try calc("4^0,5") == "2")
        #expect(try calc("√16") == "4")
        #expect(try calc("√(2 + 2)") == "2")
        #expect(try calc("sqrt(2)") == "1,4142135624")
        #expect(try calc("1,1^10") == "2,5937424601")
    }

    @Test("Un pourcentage : 50 % vaut 0,5, et ajouté ou retranché c'est un pourcentage de ce qui précède")
    func percent() throws {
        #expect(try calc("50%") == "0,5")
        #expect(try calc("200 × 15%") == "30")
        #expect(try calc("200 + 10%") == "220")
        #expect(try calc("200 - 10%") == "180")
        #expect(try calc("200 + 10% + 10%") == "242", "Chaque pourcentage porte sur le total d'avant")
        #expect(try calc("(100 + 100) × 10%") == "20")
    }

    @Test("Multiplication sans signe")
    func implicitMultiplication() throws {
        #expect(try calc("2x", ["x": 5]) == "10")
        #expect(try calc("3(4 + 1)") == "15")
        #expect(try calc("(1 + 1)(2 + 2)") == "8")
        #expect(try calc("2π") == "6,2831853072")
        #expect(try calc("2 √9") == "6")
    }

    @Test("Variables et constantes")
    func variables() throws {
        #expect(try calc("loyer × 12", ["loyer": 850]) == "10\u{202F}200")
        #expect(try calc("pi") == "3,1415926536")
        #expect(try calc("e") == "2,7182818285")
        #expect(throws: MathError.undefinedVariable("prix")) { try MathExpression("prix × 2").evaluate() }
        #expect(try MathExpression("a + b × pi").variables == ["a", "b"])
    }

    @Test("Les fonctions : trigonométrie, logarithmes, arrondis, max et min")
    func functions() throws {
        #expect(try calc("sin(30°)") == "0,5")
        #expect(try calc("cos(60°)") == "0,5")
        #expect(try calc("sin(0)") == "0")
        #expect(try calc("atan(1) × 4") == "3,1415926536")
        #expect(try calc("ln(e)") == "1")
        #expect(try calc("log(1000)") == "3")
        #expect(try calc("exp(0)") == "1")
        #expect(try calc("abs(-7,5)") == "7,5")
        #expect(try calc("round(2,567; 2)") == "2,57")
        #expect(try calc("arrondi(2,5)") == "3")
        #expect(try calc("floor(2,9)") == "2")
        #expect(try calc("plafond(2,1)") == "3")
        #expect(try calc("max(2; 7; 4)") == "7")
        #expect(try calc("min(2; 7; 4)") == "2")
        #expect(try calc("RACINE(81)") == "9", "Les noms de fonctions ne tiennent pas compte de la casse")
    }

    @Test("Ce qui n'est pas un calcul est refusé, sans erreur bruyante")
    func failures() {
        fails("")
        fails("   ")
        fails("12 +")
        fails("* 3")
        fails("(1 + 2")
        fails("1 + 2)")
        fails("12 mots")
        fails("2 $ 3")
        fails("1 / 0", .divisionByZero)
        fails("1 / (2 - 2)", .divisionByZero)
        fails("0^-1", .divisionByZero)
        fails("√(-4)", .domain)
        fails("ln(0)", .domain)
        fails("asin(2)", .domain)
        fails("(-8)^0,5", .domain)
        fails("sin()")
        fails("max()")
        fails("sqrt(1; 2)")
        fails("a + 1", .undefinedVariable("a"))
        fails("1,2,3")
        fails("12 345 6")
        fails("2 3", .syntax)
    }

    @Test("Un « x » entre deux nombres multiplie, comme on l'écrit au clavier de l'iPhone (D180)")
    func letterXMultiplies() throws {
        #expect(try calc("12 x 3") == "36")
        #expect(try calc("12 X 3") == "36")
        #expect(try calc("12x 3") == "36")
        #expect(try calc("(2 + 3) x 4") == "20")
        #expect(try calc("2 x 3,5") == "7")
        #expect(try calc("50 % x 4") == "2")
        #expect(NoteMath.result(after: "12 x 3 =") == "36", "L'exemple des notes de revue et de la fiche")
        // Collé à un nombre ou devant autre chose qu'un nombre, « x » reste une variable.
        #expect(try calc("2x", ["x": 5]) == "10")
        #expect(try calc("x + 1", ["x": 5]) == "6")
        #expect(try calc("3 x", ["x": 5]) == "15")
        #expect(try calc("2x(3)", ["x": 5]) == "30")
        // Entre deux nombres, c'était une erreur : le signe de la multiplication gagne, même si une variable x existe.
        #expect(try calc("2 x 3", ["x": 5]) == "6")
        fails("x 3", .syntax)
    }

    @Test("Une expression trop imbriquée est refusée sans faire déborder la pile (D180)")
    @MainActor
    func deepNestingIsRefused() throws {
        let parentheses = String(repeating: "(", count: 3_000) + "1" + String(repeating: ")", count: 3_000)
        fails(parentheses, .syntax)
        fails(String(repeating: "-", count: 5_000) + "1", .syntax)
        fails(String(repeating: "√", count: 5_000) + "4", .syntax)
        fails(Array(repeating: "2", count: 3_000).joined(separator: "^"), .syntax)
        #expect(NoteMath.result(after: parentheses + " =") == nil)
        #expect(GraphFunction(text: String(repeating: "(", count: 3_000) + "x" + String(repeating: ")", count: 3_000)) == nil)
        // Une imbrication ordinaire passe toujours.
        let usual = String(repeating: "(", count: 30) + "1 + 1" + String(repeating: ")", count: 30)
        #expect(try calc(usual) == "2")
    }

    @Test("Un nombre énorme ne plante pas : il s'écrit en notation scientifique, ou le calcul est refusé")
    func hugeNumbers() throws {
        let nines = String(repeating: "9", count: 60)
        let product = try MathExpression("\(nines) × \(nines)").evaluate()
        #expect(MathFormat.string(product).contains("e"))
        fails("2^1000", .overflow)
        fails("2^2000")
        fails("10^500")
        #expect(MathFormat.string(Decimal(string: "1e20") ?? 0) == "1e+20")
        #expect(MathFormat.string(0) == "0")
        #expect(MathFormat.string(-0) == "0")
    }

    @Test("Le texte d'un résultat : après « = », rien si la ligne n'est pas un calcul")
    func resultAfterEquals() {
        #expect(NoteMath.result(after: "12 × 3 =") == "36")
        #expect(NoteMath.result(after: "  (450 − 50) / 4 = ") == "100")
        #expect(NoteMath.result(after: "loyer × 12 =", variables: ["loyer": 850]) == "10\u{202F}200")
        #expect(NoteMath.result(after: "Rendez-vous demain =") == nil)
        #expect(NoteMath.result(after: "1 / 0 =") == nil)
        #expect(NoteMath.result(after: "x = 5 =") == nil)
        #expect(NoteMath.result(after: "12 × 3") == nil, "Sans « = », pas de résultat")
        #expect(NoteMath.result(after: "=") == nil)
    }

    @Test("Un nom reçoit une valeur sur sa ligne")
    func definitions() {
        #expect(NoteMath.definition(in: "loyer = 850", variables: [:])?.name == "loyer")
        #expect(NoteMath.definition(in: "loyer = 850", variables: [:])?.value == 850)
        #expect(NoteMath.definition(in: "annuel = loyer × 12", variables: ["loyer": 850])?.value == 10_200)
        #expect(NoteMath.definition(in: "prix = 19,99", variables: [:])?.value == Decimal(string: "19.99"))
        #expect(NoteMath.definition(in: "2x = 4", variables: [:]) == nil, "« 2x » n'est pas un nom")
        #expect(NoteMath.definition(in: "x = y + 1", variables: [:]) == nil, "y n'a pas de valeur")
        #expect(NoteMath.definition(in: "pi = 3", variables: [:]) == nil, "Une constante ne se redéfinit pas")
        #expect(NoteMath.definition(in: "sqrt = 3", variables: [:]) == nil)
        #expect(NoteMath.definition(in: "a = b = 3", variables: [:]) == nil)
        #expect(NoteMath.definition(in: "Un texte sans égal", variables: [:]) == nil)
    }

    @Test("Équations à une inconnue : premier et second degré")
    func equations() {
        #expect(EquationSolver.solution(of: "2x + 3 = 11") == "x = 4")
        #expect(EquationSolver.solution(of: "x + 1 = 2x - 5") == "x = 6")
        #expect(EquationSolver.solution(of: "3(x - 2) = 9") == "x = 5")
        #expect(EquationSolver.solution(of: "x / 4 = 2,5") == "x = 10")
        #expect(EquationSolver.solution(of: "x² - 4 = 0") == "x = -2 ou x = 2")
        #expect(EquationSolver.solution(of: "x^2 - 4x + 3 = 0") == "x = 1 ou x = 3")
        #expect(EquationSolver.solution(of: "x² = 9") == "x = -3 ou x = 3")
        #expect(EquationSolver.solution(of: "(x + 1)(x - 1) = 0") == "x = -1 ou x = 1")
        #expect(EquationSolver.solution(of: "x² - 2x + 1 = 0") == "x = 1", "Une racine double n'est écrite qu'une fois")
        #expect(EquationSolver.solution(of: "prix × 2 = 10") == "prix = 5")
        #expect(EquationSolver.solution(of: "a x = 6", variables: ["a": 3]) == "x = 2")
        #expect(NoteMath.result(after: "2x + 3 = 11 →") == "x = 4")
    }

    @Test("Pas de solution quand il n'y en a pas, ou plus d'une inconnue")
    func equationFailures() {
        #expect(EquationSolver.solution(of: "x² + 1 = 0") == nil, "Pas de solution réelle")
        #expect(EquationSolver.solution(of: "x = x + 1") == nil, "Jamais vraie")
        #expect(EquationSolver.solution(of: "x + 1 = x + 1") == nil, "Toujours vraie")
        #expect(EquationSolver.solution(of: "x + y = 3") == nil, "Deux inconnues")
        #expect(EquationSolver.solution(of: "x³ = 8") == nil, "Troisième degré")
        #expect(EquationSolver.solution(of: "x × x × x = 8") == nil)
        #expect(EquationSolver.solution(of: "12 = 12") == nil, "Pas d'inconnue")
        #expect(EquationSolver.solution(of: "2x + 3") == nil, "Pas d'égalité")
        #expect(EquationSolver.solution(of: "1 / x = 2") == nil, "Division par l'inconnue")
        #expect(EquationSolver.solution(of: "sin(x) = 0") == nil)
        #expect(EquationSolver.solution(of: "x = 5 = 6") == nil)
    }

    @Test("Tracer : la valeur en un point, ou rien hors du domaine")
    func sampling() throws {
        let line = try MathExpression("2x + 1")
        #expect(line.value(at: 3, variable: "x") == 7)
        let root = try MathExpression("√x")
        #expect(root.value(at: 9, variable: "x") == 3)
        #expect(root.value(at: -1, variable: "x") == nil)
        #expect(try MathExpression("1 / x").value(at: 0, variable: "x") == nil)
        #expect(try MathExpression("a x").value(at: 2, variable: "x", variables: ["a": 5]) == 10)
    }

    @Test("Un résultat s'enregistre avec sa plage, et un bloc sans résultat garde son ancienne forme")
    func calculationSpanCoding() throws {
        let span = NoteBlock.Span(location: 8, length: 2, isCalculation: true)
        let data = try JSONEncoder().encode(NoteBlock(text: "7 × 6 = 42", spans: [span]))
        #expect(try JSONDecoder().decode(NoteBlock.self, from: data).spans == [span])
        #expect(String(decoding: data, as: UTF8.self).contains("\"calc\":true"))
        let plain = try JSONEncoder().encode(NoteBlock(text: "x", spans: [NoteBlock.Span(location: 0, length: 1, style: .bold)]))
        #expect(!String(decoding: plain, as: UTF8.self).contains("calc"))
        // Deux résultats voisins ne fusionnent pas, un résultat seul est gardé.
        let cleaned = NoteBlock.cleaned(
            [
                NoteBlock.Span(location: 0, length: 2, isCalculation: true),
                NoteBlock.Span(location: 2, length: 2, isCalculation: true),
            ], textLength: 4
        )
        #expect(cleaned.count == 2)
    }
}
