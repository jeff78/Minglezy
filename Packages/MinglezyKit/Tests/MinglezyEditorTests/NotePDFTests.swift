import MinglezyCore
import PDFKit
import Testing
import UIKit

@testable import MinglezyEditor

/// Le PDF d'une note (décision D119).
@MainActor
@Suite("PDF d'une note")
struct NotePDFTests {
    private func document(
        title: String = "Titre",
        _ blocks: [NoteBlock],
        image: @escaping (NoteBlock) -> UIImage? = { _ in nil },
        taskIsDone: @escaping (UUID) -> Bool? = { _ in nil }
    ) throws -> PDFDocument {
        let data = NotePDF.render(title: title, blocks: blocks, image: image, taskIsDone: taskIsDone)
        return try #require(PDFDocument(data: data))
    }

    private func picture(width: CGFloat, height: CGFloat) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: width, height: height)).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
    }

    @Test("Une note vide donne une page, avec son titre")
    func empty() throws {
        let pdf = try document([])
        #expect(pdf.pageCount == 1)
        #expect(pdf.string?.contains("Titre") == true)
        #expect(pdf.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String == "Titre")
    }

    @Test("Chaque genre de bloc est écrit dans le PDF")
    func allKinds() throws {
        let taskId = UUID()
        let pdf = try document(
            [
                NoteBlock(kind: .heading, text: "Sous-titre"),
                NoteBlock(text: "Un paragraphe"),
                NoteBlock(kind: .bullet, text: "Une puce"),
                NoteBlock(kind: .numbered, text: "Premier"),
                NoteBlock(kind: .numbered, text: "Second"),
                NoteBlock(kind: .checkbox, text: "À faire"),
                NoteBlock(kind: .checkbox, text: "Faite", isChecked: true),
                NoteBlock(kind: .checkbox, text: "Liée", isChecked: false, taskId: taskId),
                NoteBlock(kind: .quote, text: "Une citation"),
                NoteBlock(kind: .monospaced, text: "let x = 1"),
                NoteBlock(kind: .table, cells: [["Nom", "Prix"], ["Pain", "2 €"]]),
                NoteBlock(kind: .link, text: "Apple", url: "https://www.apple.com/fr/"),
            ],
            taskIsDone: { $0 == taskId ? true : nil }
        )
        let text = try #require(pdf.string)
        for expected in [
            "Sous-titre", "Un paragraphe", "Une puce", "1.", "Premier", "2.", "Second", "À faire", "Faite", "Liée", "Une citation",
            "let x = 1", "Nom", "Prix", "Pain", "2 €", "Apple",
        ] {
            #expect(text.contains(expected), "« \(expected) » manque")
        }
        // La case liée prend l'état de sa tâche : deux cases cochées (« Faite » et « Liée »), une vide.
        #expect(text.filter { $0 == "☑" }.count == 2)
        #expect(text.filter { $0 == "☐" }.count == 1)
    }

    @Test("Une longue note passe sur plusieurs pages sans rien perdre")
    func manyPages() throws {
        let blocks = (1...300).map { NoteBlock(text: "Paragraphe numéro \($0) de la note") }
        let pdf = try document(blocks)
        #expect(pdf.pageCount > 3)
        let text = try #require(pdf.string)
        #expect(text.contains("Paragraphe numéro 1 de la note"))
        #expect(text.contains("Paragraphe numéro 150 de la note"))
        #expect(text.contains("Paragraphe numéro 300 de la note"))
        // Rien ne déborde de la page : aucune page ne porte plus de lignes qu'il n'en tient.
        for index in 0..<pdf.pageCount {
            let lines = (pdf.page(at: index)?.string ?? "").split(whereSeparator: \.isNewline).count
            #expect(lines <= 50, "page \(index + 1) : \(lines) lignes")
        }
    }

    @Test("Un paragraphe plus long qu'une page est coupé entre deux lignes, sans perdre un mot")
    func hugeParagraph() throws {
        let words = (1...3000).map { "mot\($0)" }
        let pdf = try document([NoteBlock(text: words.joined(separator: " "))])
        #expect(pdf.pageCount > 1)
        let found = Set((pdf.string ?? "").split { $0 == " " || $0.isNewline }.map(String.init))
        #expect(words.allSatisfy { found.contains($0) })
    }

    @Test("Une image trop grande est ramenée à la page")
    func largeImage() throws {
        let block = NoteBlock(kind: .image, attachmentId: UUID())
        let huge = picture(width: 3000, height: 6000)
        let pdf = try document([NoteBlock(text: "Avant"), block, NoteBlock(text: "Après")], image: { _ in huge })
        let text = try #require(pdf.string)
        #expect(text.contains("Avant") && text.contains("Après"))
        for index in 0..<pdf.pageCount {
            let bounds = try #require(pdf.page(at: index)).bounds(for: .mediaBox)
            #expect(bounds.width > 595 && bounds.width < 596)
        }
    }

    @Test("Une image qui manque est remplacée par une ligne avec son nom")
    func missingImage() throws {
        let pdf = try document([NoteBlock(kind: .file, text: "Contrat.pdf", attachmentId: UUID())])
        #expect(pdf.string?.contains("Contrat.pdf") == true)
    }

    @Test("Le texte reste noir sur fond blanc, même quand l'appareil est en mode sombre")
    func ignoresDarkMode() throws {
        // Les couleurs du PDF sont fixes : aucune ne dépend de l'apparence.
        #expect(PDFStyle.ink.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) == .black)
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        let light = UITraitCollection(userInterfaceStyle: .light)
        for color in [NoteBlock.TextColor.blue, .orange, .green] {
            let resolved = PDFStyle.color(color)
            #expect(resolved.resolvedColor(with: dark) == resolved.resolvedColor(with: light))
        }
    }
}
