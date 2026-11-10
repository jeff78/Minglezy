import Foundation

/// Les langues de l'interface (décision D140).
///
/// iOS choisit seul la langue de l'app : la première langue de l'iPhone, dans l'ordre de ses réglages, qui est traduite.
/// Une variante régionale prend la traduction la plus proche (Mexique et Argentine prennent l'espagnol d'Amérique latine,
/// Australie et Inde l'anglais britannique, Taïwan et Hong Kong le chinois traditionnel). Sans aucune langue traduite,
/// c'est l'anglais américain, la langue de développement de l'app et de ses modules. Il n'y a pas de réglage dans l'app :
/// on change de langue pour Minglezy dans les réglages de l'iPhone, comme pour toute app.
///
/// Les catalogues `.xcstrings` ont l'anglais comme langue source. Leurs clés restent les textes français écrits dans
/// le code, et le français y est une traduction comme les autres.
public enum AppLanguages {
    /// Les langues entièrement traduites, telles que les catalogues les nomment. Une langue n'entre ici
    /// que quand toutes ses chaînes sont traduites : le test des catalogues le vérifie.
    public static let supported = [
        "en", "en-GB", "fr", "de", "es", "es-419", "it", "pt-BR", "pt-PT", "ru", "ja", "ko", "zh-Hans", "zh-Hant", "hi",
    ]

    /// La langue de repli, quand aucune langue de l'iPhone n'est traduite.
    public static let fallback = "en"
}
