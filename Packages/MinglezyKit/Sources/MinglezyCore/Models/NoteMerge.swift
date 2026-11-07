import Foundation

/// La fusion de deux versions d'une même note, à partir de leur version commune (décision D113, jalon 3). Elle ne perd jamais rien
/// et donne le même résultat quel que soit le côté qui fusionne, pour que deux appareils qui fusionnent chacun de leur côté
/// finissent avec la même note.
///
/// Deux personnes qui écrivent dans des paragraphes différents gardent chacune le leur. Dans le même paragraphe, le texte est fusionné
/// caractère par caractère quand il n'a pas de mise en forme. Quand les deux ont modifié la même chose de façon différente et qu'aucune
/// fusion n'est possible, les deux versions sont gardées l'une après l'autre, dans un ordre qui ne dépend que de leur contenu.
public enum NoteMerge {
    public static func merge(base: [NoteBlock], local: [NoteBlock], remote: [NoteBlock]) -> [NoteBlock] {
        if local == remote { return local }
        if local == base { return remote }
        if remote == base { return local }
        return Diff3.merge(base: base, local: local, remote: remote, resolve: resolveBlocks)
    }

    /// Le titre : une modification d'un seul côté suit ce côté. Modifié des deux côtés, la plus récente l'emporte, et à égalité le texte
    /// le plus petit, pour que tous les appareils choisissent pareil.
    public static func mergeTitle(base: String, local: String, remote: String, localIsNewer: Bool) -> String {
        if local == remote { return local }
        if local == base { return remote }
        if remote == base { return local }
        if localIsNewer != (local > remote) { return local < remote ? local : remote }
        return localIsNewer ? local : remote
    }

    // MARK: - Blocs

    private static func resolveBlocks(base: [NoteBlock], local: [NoteBlock], remote: [NoteBlock]) -> [NoteBlock] {
        // Supprimé d'un côté : ce que l'autre côté n'a pas touché disparaît, ce qu'il a modifié ou ajouté reste, rien n'est perdu.
        if local.isEmpty { return remote.filter { !base.contains($0) } }
        if remote.isEmpty { return local.filter { !base.contains($0) } }
        // Des paragraphes voisins modifiés chacun d'un côté tombent dans le même conflit : sans ajout ni suppression, on les fusionne un à un.
        if base.count == local.count, base.count == remote.count {
            return base.indices.flatMap { resolveElement(base[$0], local[$0], remote[$0]) }
        }
        // Sinon, ce que les deux côtés ont gardé de la version commune, puis ce que chacun a ajouté ou modifié, dans un ordre qui ne
        // dépend que du contenu. Rien n'est perdu et rien n'est dupliqué.
        let kept = base.filter { local.contains($0) && remote.contains($0) }
        let localNew = local.filter { !base.contains($0) }
        let remoteNew = remote.filter { !base.contains($0) && !localNew.contains($0) }
        return kept + ordered(localNew, remoteNew)
    }

    /// Un paragraphe de la version commune, vu des deux côtés.
    private static func resolveElement(_ base: NoteBlock, _ local: NoteBlock, _ remote: NoteBlock) -> [NoteBlock] {
        if local == base { return [remote] }
        if remote == base || local == remote { return [local] }
        if let merged = mergeBlock(base, local, remote) { return [merged] }
        return ordered([local], [remote])
    }

    private static func ordered(_ first: [NoteBlock], _ second: [NoteBlock]) -> [NoteBlock] {
        NoteContent.encode(first) <= NoteContent.encode(second) ? first + second : second + first
    }

    /// Le bloc sans son texte ni ses mises en forme : tout le reste (genre, case cochée, lien, taille, alignement…).
    private static func skeleton(_ block: NoteBlock) -> NoteBlock {
        var copy = block
        copy.text = ""
        copy.spans = []
        return copy
    }

    /// Fusionne un même paragraphe modifié des deux côtés. `nil` si ce n'est pas possible.
    private static func mergeBlock(_ base: NoteBlock, _ local: NoteBlock, _ remote: NoteBlock) -> NoteBlock? {
        let baseSkeleton = skeleton(base)
        let localSkeleton = skeleton(local)
        let remoteSkeleton = skeleton(remote)
        let merged: NoteBlock
        if localSkeleton == baseSkeleton {
            merged = remoteSkeleton
        } else if remoteSkeleton == baseSkeleton || remoteSkeleton == localSkeleton {
            merged = localSkeleton
        } else {
            return nil
        }

        let localTextChanged = local.text != base.text || local.spans != base.spans
        let remoteTextChanged = remote.text != base.text || remote.spans != base.spans
        var result = merged
        if !localTextChanged {
            result.text = remote.text
            result.spans = remote.spans
        } else if !remoteTextChanged || (local.text == remote.text && local.spans == remote.spans) {
            result.text = local.text
            result.spans = local.spans
        } else {
            // Les deux ont modifié le texte : sans mise en forme, on le fusionne caractère par caractère. Avec, les positions des
            // mises en forme ne se déplacent pas toutes seules.
            guard base.spans.isEmpty, local.spans.isEmpty, remote.spans.isEmpty else { return nil }
            let characters = Diff3.merge(
                base: Array(base.text),
                local: Array(local.text),
                remote: Array(remote.text)
            ) { base, local, remote in
                if local.isEmpty && !base.isEmpty { return remote }
                if remote.isEmpty && !base.isEmpty { return local }
                let first = String(local)
                let second = String(remote)
                return Array(first <= second ? first + second : second + first)
            }
            result.text = String(characters)
        }
        return result
    }
}

/// La fusion à trois voies d'une suite d'éléments, à la manière de `diff3`.
enum Diff3 {
    /// Au-delà, on ne cherche pas ce que les deux versions ont en commun au milieu : une note énorme ne bloque pas l'écran.
    private static let maximumCells = 4_000_000

    static func merge<Element: Equatable>(
        base: [Element],
        local: [Element],
        remote: [Element],
        resolve: (_ base: [Element], _ local: [Element], _ remote: [Element]) -> [Element]
    ) -> [Element] {
        let localMatches = matches(base, local)
        let remoteMatches = matches(base, remote)
        var result: [Element] = []
        var baseStart = 0
        var localStart = 0
        var remoteStart = 0

        while true {
            // Le prochain élément de la version commune qui se retrouve des deux côtés.
            var stable = baseStart
            while stable < base.count, localMatches[stable] == nil || remoteMatches[stable] == nil { stable += 1 }
            let localEnd = stable == base.count ? local.count : localMatches[stable]!
            let remoteEnd = stable == base.count ? remote.count : remoteMatches[stable]!

            let baseChunk = Array(base[baseStart..<stable])
            let localChunk = Array(local[localStart..<localEnd])
            let remoteChunk = Array(remote[remoteStart..<remoteEnd])
            if localChunk == baseChunk {
                result += remoteChunk
            } else if remoteChunk == baseChunk || localChunk == remoteChunk {
                result += localChunk
            } else {
                result += resolve(baseChunk, localChunk, remoteChunk)
            }

            guard stable < base.count else { break }
            result.append(base[stable])
            baseStart = stable + 1
            localStart = localEnd + 1
            remoteStart = remoteEnd + 1
        }
        return result
    }

    /// Pour chaque élément de `first`, sa place dans `second` quand les deux suites le partagent (plus longue sous-suite commune).
    static func matches<Element: Equatable>(_ first: [Element], _ second: [Element]) -> [Int?] {
        var result = [Int?](repeating: nil, count: first.count)
        var prefix = 0
        while prefix < first.count, prefix < second.count, first[prefix] == second[prefix] {
            result[prefix] = prefix
            prefix += 1
        }
        var suffix = 0
        while suffix < first.count - prefix, suffix < second.count - prefix, first[first.count - 1 - suffix] == second[second.count - 1 - suffix] {
            result[first.count - 1 - suffix] = second.count - 1 - suffix
            suffix += 1
        }
        let rows = first.count - prefix - suffix
        let columns = second.count - prefix - suffix
        guard rows > 0, columns > 0, rows * columns <= maximumCells else { return result }

        // Table des longueurs : `table[row][column]` est la longueur commune des fins `first[row...]` et `second[column...]`.
        let width = columns + 1
        var table = [Int32](repeating: 0, count: (rows + 1) * width)
        for row in stride(from: rows - 1, through: 0, by: -1) {
            for column in stride(from: columns - 1, through: 0, by: -1) {
                if first[prefix + row] == second[prefix + column] {
                    table[row * width + column] = table[(row + 1) * width + column + 1] + 1
                } else {
                    table[row * width + column] = max(table[(row + 1) * width + column], table[row * width + column + 1])
                }
            }
        }
        var row = 0
        var column = 0
        while row < rows, column < columns {
            if first[prefix + row] == second[prefix + column] {
                result[prefix + row] = prefix + column
                row += 1
                column += 1
            } else if table[(row + 1) * width + column] >= table[row * width + column + 1] {
                row += 1
            } else {
                column += 1
            }
        }
        return result
    }
}
