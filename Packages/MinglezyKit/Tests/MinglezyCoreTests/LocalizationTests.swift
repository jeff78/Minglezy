import Foundation
import Testing

@testable import MinglezyCore

/// Les traductions de l'interface (décision D140). Les catalogues sont lus dans le dépôt : chaque langue prise en charge
/// doit être complète, garder les mêmes variables que le texte d'origine et suivre la règle de ponctuation.
@Suite("Langues")
struct LocalizationTests {
    /// Une chaîne d'un catalogue dans une langue : son texte, ou chacune de ses variantes (pluriels, phrases Siri).
    struct Translation {
        let catalog: String
        let key: String
        let language: String
        let variant: String
        let value: String
    }

    static let repository = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent()

    static func catalogURLs() throws -> [URL] {
        let places = [repository.appending(path: "Minglezy/Resources")]
            + (try FileManager.default.contentsOfDirectory(
                at: repository.appending(path: "Packages/MinglezyKit/Sources"), includingPropertiesForKeys: nil
            )).map { $0.appending(path: "Resources") }
        return places.flatMap { folder in
            ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "xcstrings" }
        }
    }

    /// Les entrées à traduire de chaque catalogue : `[nom du catalogue: [clé: entrée]]`.
    static func entries() throws -> [String: [String: [String: Any]]] {
        var result: [String: [String: [String: Any]]] = [:]
        for url in try catalogURLs() {
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any]
            let strings = json?["strings"] as? [String: [String: Any]] ?? [:]
            let name = url.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent + "/" + url.lastPathComponent
            result[name] = strings.filter { $0.value["shouldTranslate"] as? Bool != false }
        }
        return result
    }

    /// Un texte d'une localisation, avec sa variante (« one », « phrase 2 ») et son état.
    struct Value {
        let variant: String
        let value: String
        let translated: Bool
    }

    /// Les textes d'une localisation : une valeur, les variantes de pluriel ou les phrases d'un raccourci.
    static func values(of localization: [String: Any]) -> [Value] {
        if let unit = localization["stringUnit"] as? [String: Any] {
            return [Value(variant: "", value: unit["value"] as? String ?? "", translated: unit["state"] as? String == "translated")]
        }
        if let set = localization["stringSet"] as? [String: Any] {
            let translated = set["state"] as? String == "translated"
            return (set["values"] as? [String] ?? []).enumerated().map {
                Value(variant: "phrase \($0.offset + 1)", value: $0.element, translated: translated)
            }
        }
        let plural = (localization["variations"] as? [String: Any])?["plural"] as? [String: [String: Any]] ?? [:]
        return plural.sorted { $0.key < $1.key }.flatMap { category, node in
            values(of: node).map { Value(variant: category, value: $0.value, translated: $0.translated) }
        }
    }

    static func translations() throws -> [Translation] {
        try entries().flatMap { catalog, strings in
            strings.flatMap { key, entry in
                let localizations = entry["localizations"] as? [String: [String: Any]] ?? [:]
                return localizations.flatMap { language, localization in
                    values(of: localization).map {
                        Translation(catalog: catalog, key: key, language: language, variant: $0.variant, value: $0.value)
                    }
                }
            }
        }
    }

    /// Les variables d'un texte, sans leur position : `%1$@` et `%@` comptent tous deux comme `@`.
    static func specifiers(in text: String) -> [String] {
        let pattern = /%(?:\d+\$)?(lld|ld|d|@|f)|\$\{(\w+)\}/
        return text.matches(of: pattern).map { String($0.output.1 ?? $0.output.2 ?? "") }.sorted()
    }

    @Test("Les catalogues sont trouvés dans le dépôt")
    func catalogsFound() throws {
        let names = try Self.entries().keys.sorted()
        #expect(names.count == 7, "\(names)")
    }

    @Test("Chaque langue prise en charge traduit toutes les chaînes", arguments: AppLanguages.supported)
    func complete(language: String) throws {
        var missing: [String] = []
        for (catalog, strings) in try Self.entries() {
            for (key, entry) in strings {
                let localization = (entry["localizations"] as? [String: [String: Any]])?[language]
                let values = localization.map(Self.values(of:)) ?? []
                if values.isEmpty || values.contains(where: { !$0.translated || $0.value.isEmpty }) {
                    missing.append("\(catalog) « \(key) »")
                }
            }
        }
        #expect(missing.isEmpty, "\(missing.count) chaînes sans traduction en \(language) :\n\(missing.sorted().joined(separator: "\n"))")
    }

    @Test("Une traduction garde les variables du texte d'origine")
    func sameSpecifiers() throws {
        var wrong: [String] = []
        for translation in try Self.translations() {
            // Un raccourci Siri nomme l'app dans chaque phrase. La variante « one » d'un pluriel peut écrire le nombre en toutes lettres.
            if translation.variant.hasPrefix("phrase") || translation.variant == "one" || translation.variant == "zero" { continue }
            if translation.key.hasPrefix("NS") { continue }
            if Self.specifiers(in: translation.value) != Self.specifiers(in: translation.key) {
                wrong.append("\(translation.language) \(translation.catalog) « \(translation.key) » → « \(translation.value) »")
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) traductions aux variables différentes :\n\(wrong.sorted().joined(separator: "\n"))")
    }

    @Test("Aucun texte n'a de deux-points, de point-virgule ni de tiret, dans aucune langue")
    func punctuation() throws {
        // Les deux-points entre deux chiffres (une heure) et les traits d'union dans un mot restent permis.
        let forbidden = /[;；：︰]|(?:^|\D):|:(?:\D|$)|\s[-‐‑]\s|[–—―－]/
        var wrong: [String] = []
        for translation in try Self.translations() where translation.value.contains(forbidden) {
            wrong.append("\(translation.language) \(translation.catalog) « \(translation.value) »")
        }
        for (catalog, strings) in try Self.entries() {
            for key in strings.keys where !key.hasPrefix("NS") && key.contains(forbidden) {
                wrong.append("source \(catalog) « \(key) »")
            }
        }
        #expect(wrong.isEmpty, "\(wrong.count) textes enfreignent la règle :\n\(wrong.sorted().joined(separator: "\n"))")
    }

    @Test("Aucune langue en trop dans les catalogues")
    func onlySupportedLanguages() throws {
        let present = Set(try Self.translations().map(\.language))
        #expect(present.subtracting(AppLanguages.supported).isEmpty, "\(present.sorted())")
    }

    @Test("Les modules compilent l'anglais comme langue de repli et toutes les langues prises en charge")
    func compiledBundle() {
        #expect(Bundle.minglezyCore.bundleURL.lastPathComponent == "MinglezyKit_MinglezyCore.bundle")
        #expect(Bundle.minglezyCore.developmentLocalization == AppLanguages.fallback)
        #expect(Set(Bundle.minglezyCore.localizations).isSuperset(of: AppLanguages.supported), "\(Bundle.minglezyCore.localizations)")
    }

    /// Le choix que fait iOS parmi nos langues, pour une liste de langues de l'iPhone. C'est l'algorithme du système :
    /// ces tests vérifient que les traductions déclarées donnent bien le comportement voulu.
    static func chosen(_ preferences: [String]) -> String? {
        Bundle.preferredLocalizations(from: AppLanguages.supported, forPreferences: preferences).first
    }

    @Test("La langue de l'iPhone est prise quand elle est traduite, avec sa variante régionale")
    func deviceLanguage() {
        #expect(Self.chosen(["fr-FR"]) == "fr")
        #expect(Self.chosen(["fr-CA"]) == "fr")
        #expect(Self.chosen(["en-US"]) == "en")
        #expect(Self.chosen(["en-GB"]) == "en-GB")
        #expect(Self.chosen(["en-AU"]) == "en-GB")
        #expect(Self.chosen(["en-IN"]) == "en-GB")
        #expect(Self.chosen(["en-CA"]) == "en")
        #expect(Self.chosen(["de-DE"]) == "de")
        #expect(Self.chosen(["de-AT"]) == "de")
        #expect(Self.chosen(["de-CH"]) == "de")
        #expect(Self.chosen(["es-ES"]) == "es")
        #expect(Self.chosen(["es-MX"]) == "es-419")
        #expect(Self.chosen(["es-AR"]) == "es-419")
        #expect(Self.chosen(["es-US"]) == "es-419")
        #expect(Self.chosen(["it-IT"]) == "it")
        #expect(Self.chosen(["it-CH"]) == "it")
        #expect(Self.chosen(["pt-BR"]) == "pt-BR")
        #expect(Self.chosen(["pt-PT"]) == "pt-PT")
        #expect(Self.chosen(["pt-AO"]) == "pt-PT")
        #expect(Self.chosen(["ru-RU"]) == "ru")
        #expect(Self.chosen(["ja-JP"]) == "ja")
        #expect(Self.chosen(["ko-KR"]) == "ko")
        #expect(Self.chosen(["zh-Hans-CN"]) == "zh-Hans")
        #expect(Self.chosen(["zh-CN"]) == "zh-Hans")
        #expect(Self.chosen(["zh-Hant-TW"]) == "zh-Hant")
        #expect(Self.chosen(["zh-TW"]) == "zh-Hant")
        #expect(Self.chosen(["zh-HK"]) == "zh-Hant")
        #expect(Self.chosen(["yue-Hant-HK"]) == "zh-Hant")
        #expect(Self.chosen(["hi-IN"]) == "hi")
    }

    @Test("Sans langue traduite, c'est l'anglais américain")
    func fallbackLanguage() {
        #expect(Self.chosen(["sv-SE"]) == AppLanguages.fallback)
        #expect(Self.chosen(["uk-UA"]) == AppLanguages.fallback)
        #expect(Self.chosen(["ca-ES"]) == AppLanguages.fallback)
    }

    @Test("La première langue traduite de l'iPhone l'emporte, dans l'ordre de ses réglages")
    func preferenceOrder() {
        #expect(Self.chosen(["sv-SE", "fr-FR", "en-US"]) == "fr")
        #expect(Self.chosen(["sv-SE", "de-DE", "fr-FR"]) == "de")
        #expect(Self.chosen(["nl-NL", "pt-BR"]) == "pt-BR")
        #expect(Self.chosen(["th-TH", "ja-JP", "en-US"]) == "ja")
        #expect(Self.chosen(["hi-IN", "en-IN"]) == "hi")
        #expect(Self.chosen(["en-IN", "hi-IN"]) == "en-GB")
        #expect(Self.chosen(["en-GB", "fr-FR"]) == "en-GB")
        #expect(Self.chosen(["nl-NL", "en-AU", "fr-FR"]) == "en-GB")
    }

    @Test("Le calcul écrit ses résultats selon la région")
    func mathFollowsRegion() throws {
        let states = Locale(identifier: "en_US")
        let germany = Locale(identifier: "de_DE")
        let value = try MathExpression("12345.5 + 1", locale: states).evaluate()
        #expect(MathFormat.string(value, locale: states) == "12,346.5")
        #expect(MathFormat.string(value, locale: germany) == "12.346,5")
        #expect(try MathExpression("1,250 × 2", locale: states).evaluate() == 2500)
        #expect(try MathExpression("1.250 × 2", locale: germany).evaluate() == 2500)
        #expect(try MathExpression("1,5 × 2", locale: states).evaluate() == 3)
        #expect(try MathExpression("1,250 × 2", locale: Locale(identifier: "fr_FR")).evaluate() == Decimal(string: "2.5"))
    }

    @Test("La lecture du texte des images ajoute les langues de l'iPhone au français et à l'anglais")
    func recognitionLanguages() {
        let supported = ["en-US", "fr-FR", "de-DE", "pt-BR", "zh-Hans", "zh-Hant", "ja-JP"]
        #expect(TextRecognizer.languages(preferred: ["de-DE"], supported: supported) == ["de-DE", "fr-FR", "en-US"])
        #expect(TextRecognizer.languages(preferred: ["pt-PT"], supported: supported) == ["pt-BR", "fr-FR", "en-US"])
        #expect(TextRecognizer.languages(preferred: ["zh-TW", "ja-JP"], supported: supported) == ["zh-Hant", "ja-JP", "fr-FR", "en-US"])
        #expect(TextRecognizer.languages(preferred: ["hi-IN"], supported: supported) == ["fr-FR", "en-US"])
        #expect(TextRecognizer.languages(preferred: ["en-GB", "fr-FR"], supported: supported) == ["en-US", "fr-FR"])
    }
}
