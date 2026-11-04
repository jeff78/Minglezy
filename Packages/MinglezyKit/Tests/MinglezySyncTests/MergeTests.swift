import Foundation
import Testing

@testable import MinglezySync

private func task(
    title: String = "Appeler",
    priority: Int64 = 0,
    due: Int64? = nil,
    updated: Int64 = 1_000
) -> SyncFields {
    var fields: SyncFields = [
        "title": .text(title),
        "priority": .integer(priority),
        "createdAt": .date(milliseconds: 0),
        "updatedAt": .date(milliseconds: updated),
    ]
    if let due { fields["dueAt"] = .date(milliseconds: due) }
    return fields
}

private func note(title: String = "Courses", blocks: String = "[]", favorite: Bool = false, updated: Int64 = 1_000) -> SyncFields {
    [
        "title": .text(title),
        "blocks": .text(blocks),
        "isFavorite": .flag(favorite),
        "createdAt": .date(milliseconds: 0),
        "updatedAt": .date(milliseconds: updated),
    ]
}

@Suite("Fusion de deux versions")
struct MergeTests {
    private let base = task().compact

    @Test("Un champ modifié seulement ici est gardé")
    func localOnly() {
        let result = SyncMerge.merge(kind: .task, base: base, local: task(priority: 3, updated: 2_000), remote: task())
        #expect(result.fields["priority"] == .integer(3))
        #expect(!result.hasContentConflict)
    }

    @Test("Un champ modifié seulement sur le serveur est repris")
    func remoteOnly() {
        let result = SyncMerge.merge(kind: .task, base: base, local: task(), remote: task(priority: 1, updated: 2_000))
        #expect(result.fields["priority"] == .integer(1))
    }

    @Test("Des champs différents modifiés des deux côtés sont tous gardés")
    func differentFields() {
        let local = task(priority: 3, updated: 2_000)
        let remote = task(due: 5_000, updated: 3_000)
        let result = SyncMerge.merge(kind: .task, base: base, local: local, remote: remote)
        #expect(result.fields["priority"] == .integer(3))
        #expect(result.fields["dueAt"] == .date(milliseconds: 5_000))
        #expect(result.fields.updatedAtMilliseconds == 3_000)
    }

    @Test("Le même champ modifié des deux côtés prend la modification la plus récente")
    func lastWriteWins() {
        let older = task(priority: 3, updated: 2_000)
        let newer = task(priority: 1, updated: 3_000)
        #expect(SyncMerge.merge(kind: .task, base: base, local: older, remote: newer).fields["priority"] == .integer(1))
        #expect(SyncMerge.merge(kind: .task, base: base, local: newer, remote: older).fields["priority"] == .integer(1))
    }

    @Test("À égalité de date, tous les appareils choisissent la même valeur")
    func tieIsDeterministic() {
        let one = task(priority: 3, updated: 2_000)
        let two = task(priority: 1, updated: 2_000)
        let first = SyncMerge.merge(kind: .task, base: base, local: one, remote: two).fields
        let second = SyncMerge.merge(kind: .task, base: base, local: two, remote: one).fields
        #expect(first == second)
    }

    @Test("Un champ vidé ici et inchangé là-bas reste vide")
    func clearedField() {
        let withDue = task(due: 5_000).compact
        let result = SyncMerge.merge(kind: .task, base: withDue, local: task(updated: 2_000), remote: task(due: 5_000))
        #expect(result.fields["dueAt"] == nil)
    }

    @Test("Sans version commune connue, une différence est un conflit tranché par la date")
    func unknownAncestor() {
        let result = SyncMerge.merge(
            kind: .task,
            base: nil,
            local: task(priority: 3, updated: 2_000),
            remote: task(priority: 1, updated: 3_000)
        )
        #expect(result.fields["priority"] == .integer(1))
    }

    @Test("Deux versions identiques donnent la même chose")
    func identical() {
        let result = SyncMerge.merge(kind: .task, base: nil, local: task(), remote: task())
        #expect(result.fields == task())
        #expect(!result.hasContentConflict)
    }

    // MARK: - Notes

    @Test("Le contenu modifié des deux côtés est un conflit, le serveur garde la place")
    func contentConflict() {
        let ancestor = note(blocks: #"[{"text":"un"}]"#).compact
        let local = note(blocks: #"[{"text":"un local"}]"#, updated: 2_000)
        let remote = note(blocks: #"[{"text":"un distant"}]"#, updated: 3_000)
        let result = SyncMerge.merge(kind: .note, base: ancestor, local: local, remote: remote)
        #expect(result.hasContentConflict)
        #expect(result.fields["blocks"] == remote["blocks"])
    }

    @Test("Le contenu modifié d'un seul côté se fusionne sans conflit")
    func contentOneSide() {
        let ancestor = note(blocks: #"[{"text":"un"}]"#).compact
        let local = note(blocks: #"[{"text":"un"}]"#, favorite: true, updated: 2_000)
        let remote = note(blocks: #"[{"text":"un deux"}]"#, updated: 3_000)
        let result = SyncMerge.merge(kind: .note, base: ancestor, local: local, remote: remote)
        #expect(!result.hasContentConflict)
        #expect(result.fields["blocks"] == remote["blocks"])
        #expect(result.fields["isFavorite"] == .flag(true))
    }

    @Test("Le même contenu écrit des deux côtés n'est pas un conflit")
    func sameContentBothSides() {
        let ancestor = note(blocks: "[]").compact
        let text = #"[{"text":"identique"}]"#
        let result = SyncMerge.merge(
            kind: .note,
            base: ancestor,
            local: note(blocks: text, updated: 2_000),
            remote: note(blocks: text, updated: 3_000)
        )
        #expect(!result.hasContentConflict)
    }

    @Test("Un long texte est comparé par son empreinte")
    func longTextFingerprint() {
        let long = String(repeating: "mot ", count: 200)
        let ancestor = note(blocks: long).compact
        #expect(ancestor["blocks"] != .text(long))
        // Inchangé ici, modifié là-bas : pas de conflit.
        let result = SyncMerge.merge(
            kind: .note,
            base: ancestor,
            local: note(blocks: long, favorite: true, updated: 2_000),
            remote: note(blocks: long + "fin", updated: 3_000)
        )
        #expect(!result.hasContentConflict)
        #expect(result.fields["blocks"] == .text(long + "fin"))
    }
}
