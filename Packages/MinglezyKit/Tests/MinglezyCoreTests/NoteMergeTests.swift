import Foundation
import Testing

@testable import MinglezyCore

@Suite("Fusion de deux versions d'une note")
struct NoteMergeTests {
    private func paragraph(_ text: String) -> NoteBlock { NoteBlock(kind: .paragraph, text: text) }
    private func texts(_ blocks: [NoteBlock]) -> [String] { blocks.map(\.text) }

    private let base = ["Titre", "Un", "Deux", "Trois", "Quatre"].map { NoteBlock(kind: .paragraph, text: $0) }

    @Test("Deux personnes qui modifient des paragraphes différents gardent chacune le leur")
    func differentParagraphs() {
        var local = base
        local[1].text = "Un modifié par Alice"
        var remote = base
        remote[3].text = "Trois modifié par Bob"
        let merged = NoteMerge.merge(base: base, local: local, remote: remote)
        #expect(texts(merged) == ["Titre", "Un modifié par Alice", "Deux", "Trois modifié par Bob", "Quatre"])
    }

    @Test("Des ajouts à des endroits différents, et un paragraphe supprimé d'un côté, se combinent")
    func insertionsAndDeletions() {
        var local = base
        local.insert(paragraph("Ajout d'Alice"), at: 2)
        var remote = base
        remote.removeLast()
        remote.append(paragraph("Cinq"))
        remote.remove(at: 1)
        let merged = NoteMerge.merge(base: base, local: local, remote: remote)
        #expect(texts(merged) == ["Titre", "Ajout d'Alice", "Deux", "Trois", "Cinq"])
    }

    @Test("Le même paragraphe modifié à deux endroits est fusionné au caractère")
    func sameParagraphCharacters() {
        let start = [paragraph("Le chat dort sur le canapé")]
        let local = [paragraph("Le gros chat dort sur le canapé")]
        let remote = [paragraph("Le chat dort sur le canapé rouge")]
        let merged = NoteMerge.merge(base: start, local: local, remote: remote)
        #expect(texts(merged) == ["Le gros chat dort sur le canapé rouge"])
    }

    @Test("Un paragraphe modifié d'un côté et supprimé de l'autre est gardé")
    func deleteAgainstModify() {
        var local = base
        local.remove(at: 2)
        var remote = base
        remote[2].text = "Deux, corrigé"
        let merged = NoteMerge.merge(base: base, local: local, remote: remote)
        #expect(texts(merged).contains("Deux, corrigé"))
        #expect(texts(merged).count == 5)
    }

    @Test("Deux modifications incompatibles du même texte sont toutes les deux gardées, dans le même ordre des deux côtés")
    func bothKept() {
        let start = [paragraph("Rendez-vous à midi")]
        var localBlock = start[0]
        localBlock.kind = .heading
        localBlock.text = "Rendez-vous à 11 h"
        var remoteBlock = start[0]
        remoteBlock.kind = .quote
        remoteBlock.text = "Rendez-vous à 14 h"
        let one = NoteMerge.merge(base: start, local: [localBlock], remote: [remoteBlock])
        let other = NoteMerge.merge(base: start, local: [remoteBlock], remote: [localBlock])
        #expect(one == other)
        #expect(Set(texts(one)) == ["Rendez-vous à 11 h", "Rendez-vous à 14 h"])
    }

    @Test("Une case cochée d'un côté et un texte modifié de l'autre se combinent")
    func attributeAndText() {
        let start = [NoteBlock(kind: .checkbox, text: "Lait")]
        var local = start
        local[0].isChecked = true
        var remote = start
        remote[0].text = "Lait entier"
        let merged = NoteMerge.merge(base: start, local: local, remote: remote)
        #expect(merged.count == 1)
        #expect(merged[0].isChecked)
        #expect(merged[0].text == "Lait entier")
    }

    @Test("Deux paragraphes voisins modifiés chacun d'un côté ne sont pas dupliqués")
    func adjacentParagraphs() {
        var local = base
        local[2].text = "Deux, par Alice"
        var remote = base
        remote[3].text = "Trois, par Bob"
        let merged = NoteMerge.merge(base: base, local: local, remote: remote)
        #expect(texts(merged) == ["Titre", "Un", "Deux, par Alice", "Trois, par Bob", "Quatre"])
        #expect(texts(NoteMerge.merge(base: base, local: remote, remote: local)) == texts(merged))
    }

    @Test("Le résultat est le même quel que soit le côté qui fusionne")
    func symmetric() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<200 {
            let start = (0..<Int.random(in: 0...8, using: &generator)).map { paragraph("p\($0)") }
            func mutate(_ list: [NoteBlock], _ tag: String) -> [NoteBlock] {
                var copy = list
                for _ in 0..<Int.random(in: 0...3, using: &generator) {
                    switch Int.random(in: 0...2, using: &generator) {
                    case 0 where !copy.isEmpty: copy.remove(at: Int.random(in: 0..<copy.count, using: &generator))
                    case 1: copy.insert(paragraph("\(tag)\(Int.random(in: 0...3, using: &generator))"), at: Int.random(in: 0...copy.count, using: &generator))
                    default:
                        if !copy.isEmpty { copy[Int.random(in: 0..<copy.count, using: &generator)].text += tag }
                    }
                }
                return copy
            }
            let local = mutate(start, "a")
            let remote = mutate(start, "b")
            let one = NoteMerge.merge(base: start, local: local, remote: remote)
            let other = NoteMerge.merge(base: start, local: remote, remote: local)
            #expect(one == other, "base \(texts(start)) local \(texts(local)) remote \(texts(remote))")
        }
    }

    @Test("Rien n'est jamais perdu : tout ce que chacun a ajouté se retrouve dans le résultat")
    func nothingIsLost() {
        var local = base
        local.insert(paragraph("A1"), at: 1)
        local[4].text = "Trois par A"
        var remote = base
        remote.append(paragraph("B1"))
        remote[1].text = "Un par B"
        let merged = texts(NoteMerge.merge(base: base, local: local, remote: remote))
        for expected in ["A1", "Trois par A", "B1", "Un par B"] { #expect(merged.contains(expected)) }
    }

    @Test("Le titre : une modification d'un seul côté suit ce côté, deux modifications gardent la plus récente")
    func title() {
        #expect(NoteMerge.mergeTitle(base: "A", local: "B", remote: "A", localIsNewer: false) == "B")
        #expect(NoteMerge.mergeTitle(base: "A", local: "A", remote: "C", localIsNewer: true) == "C")
        #expect(NoteMerge.mergeTitle(base: "A", local: "B", remote: "C", localIsNewer: true) == "B")
        #expect(NoteMerge.mergeTitle(base: "A", local: "B", remote: "C", localIsNewer: false) == "C")
    }

    @Test("Une longue note se fusionne vite")
    func longNote() {
        let start = (0..<3_000).map { paragraph("ligne \($0)") }
        var local = start
        local[10].text = "modifiée par A"
        var remote = start
        remote[2_900].text = "modifiée par B"
        let begin = Date()
        let merged = NoteMerge.merge(base: start, local: local, remote: remote)
        #expect(Date().timeIntervalSince(begin) < 2)
        #expect(merged[10].text == "modifiée par A" && merged[2_900].text == "modifiée par B")
    }
}
