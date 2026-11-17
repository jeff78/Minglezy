import Foundation
import Testing

@testable import MinglezyCore

/// Ce que l'export ne doit jamais faire : exécuter une formule dans un tableur, produire un nom de fichier
/// impossible à extraire, ou laisser des copies complètes des notes derrière lui.
@Suite("Sûreté de l'export")
struct ExportSafetyTests {
    private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

    @Test("Un champ qu'un tableur prendrait pour une formule reste du texte")
    func csvFormulaInjection() {
        #expect(TaskExport.neutralized("=HYPERLINK(\"https://exemple.com\")") == "'=HYPERLINK(\"https://exemple.com\")")
        #expect(TaskExport.neutralized("+33 6 12 34 56 78") == "'+33 6 12 34 56 78")
        #expect(TaskExport.neutralized("-50 % sur les chaussures") == "'-50 % sur les chaussures")
        #expect(TaskExport.neutralized("@SOMME(A1:A2)") == "'@SOMME(A1:A2)")
        #expect(TaskExport.neutralized("Appeler le dentiste") == "Appeler le dentiste")
        #expect(TaskExport.neutralized("2030-05-14") == "2030-05-14")
        #expect(TaskExport.neutralized("") == "")

        let task = TaskItem(title: "=1+1", details: "-cmd|' /C calc'!A0", now: fixed)
        let line = TaskExport.csv([task], locale: Locale(identifier: "en_US"), spaceName: { _ in nil }, noteTitle: { _ in nil })
            .components(separatedBy: "\r\n")[1]
        #expect(line.hasPrefix("'=1+1,'-cmd|' /C calc'!A0,"))
    }

    @Test("Un « ; » ou une virgule mettent le champ entre guillemets : aucune formule ne passe dans une autre cellule (D180)")
    func separatorsAreQuoted() {
        let task = TaskItem(title: "Courses;=1+1;", details: "a,b", now: fixed)
        for locale in [Locale(identifier: "fr_FR"), Locale(identifier: "en_US")] {
            let separator = String(TaskExport.separator(for: locale))
            let line = TaskExport.csv([task], locale: locale, spaceName: { _ in nil }, noteTitle: { _ in nil })
                .components(separatedBy: "\r\n")[1]
            #expect(line.hasPrefix("\"Courses;=1+1;\"" + separator + "\"a,b\"" + separator), "\(locale.identifier)")
        }
    }

    @Test("Comme Numbers, le séparateur suit la région : « ; » quand les décimales s'écrivent avec une virgule (D180)")
    func separatorFollowsTheRegion() {
        #expect(TaskExport.separator(for: Locale(identifier: "fr_FR")) == ";")
        #expect(TaskExport.separator(for: Locale(identifier: "de_DE")) == ";")
        #expect(TaskExport.separator(for: Locale(identifier: "pt_BR")) == ";")
        #expect(TaskExport.separator(for: Locale(identifier: "en_US")) == ",")
        #expect(TaskExport.separator(for: Locale(identifier: "en_GB")) == ",")
        #expect(TaskExport.separator(for: Locale(identifier: "ja_JP")) == ",")

        let task = TaskItem(title: "Acheter du pain", now: fixed)
        let csv = TaskExport.csv([task], locale: Locale(identifier: "fr_FR"), spaceName: { _ in nil }, noteTitle: { _ in nil })
        #expect(csv.hasPrefix("\u{FEFF}titre;details;echeance;rappel;priorite;statut;"))
        #expect(csv.components(separatedBy: "\r\n")[1] == "Acheter du pain;;;;aucune;a_faire;;;;non;;;;;")
    }

    @Test("Un nom ne dépasse jamais 200 octets, même en hindi, en emoji ou avec des accents empilés")
    func byteLimit() {
        // 80 caractères en devanagari font plusieurs centaines d'octets : aucun système ne pourrait extraire ce fichier.
        let hindi = String(repeating: "क्षि", count: 80)
        let family = String(repeating: "👨‍👩‍👧‍👦", count: 80)
        let zalgo = "a" + String(repeating: "\u{0301}", count: 300)
        for raw in [hindi, family] {
            let name = ExportPaths.clean(raw, fallback: "x")
            #expect(name.utf8.count <= ExportPaths.maximumBytes)
            #expect(!name.isEmpty && raw.hasPrefix(name))
        }
        // Un seul caractère de plus de 200 octets : le nom de secours est pris.
        #expect(ExportPaths.clean(zalgo, fallback: "Sans titre") == "Sans titre")
    }

    @Test("Les archives des exports précédents ne restent pas sur l'iPhone")
    func leftoverArchivesAreRemoved() async throws {
        let services = try AppServices.inMemory()
        let folder = FileManager.default.temporaryDirectory.appending(path: "Exports-\(UUID().uuidString)", directoryHint: .isDirectory)
        let export = ExportService(database: services.database, attachments: services.attachments, archivesDirectory: folder)
        var journal = Note(title: "Journal", now: fixed)
        journal.setBlocks([NoteBlock(text: "Une page très personnelle")])
        try await services.notes.save(journal)

        let (first, _) = try await export.makeArchive(now: fixed)
        let (second, _) = try await export.makeArchive(now: fixed)
        #expect(FileManager.default.fileExists(atPath: first.path(percentEncoded: false)))
        #expect(first != second)

        await export.removeLeftoverArchives()
        #expect(!FileManager.default.fileExists(atPath: first.path(percentEncoded: false)))
        #expect(!FileManager.default.fileExists(atPath: second.path(percentEncoded: false)))

        // Un export suivant fonctionne toujours.
        let (third, summary) = try await export.makeArchive(now: fixed)
        #expect(FileManager.default.fileExists(atPath: third.path(percentEncoded: false)))
        #expect(summary.notes == 1)
    }
}
