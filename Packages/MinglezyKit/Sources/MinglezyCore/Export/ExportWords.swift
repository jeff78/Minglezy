import Foundation

/// Les mots que l'export écrit dans les fichiers : noms des dossiers de l'archive et noms donnés à ce qui n'en a pas.
/// Ils suivent la langue de l'app au moment de l'export, et restent les mêmes d'un bout à l'autre d'une archive.
enum ExportWords {
    static var notesFolder: String { String(localized: "Notes", bundle: .minglezyCore, comment: "Dossier de l'archive d'export") }
    static var imagesFolder: String { String(localized: "Images", bundle: .minglezyCore, comment: "Dossier de l'archive d'export") }
    static var filesFolder: String { String(localized: "Fichiers", bundle: .minglezyCore, comment: "Dossier de l'archive d'export") }
    static var untitledNote: String {
        String(localized: "Sans titre", bundle: .minglezyCore, comment: "Nom d'une note exportée sans titre")
    }
    static var unnamedFolder: String { String(localized: "Sans nom", bundle: .minglezyCore, comment: "Nom d'un dossier exporté sans nom") }
    static var file: String { String(localized: "Fichier", bundle: .minglezyCore, comment: "Nom d'une pièce jointe exportée sans nom") }
    static var place: String { String(localized: "Lieu", bundle: .minglezyCore, comment: "Nom d'un lieu exporté sans nom") }
}
