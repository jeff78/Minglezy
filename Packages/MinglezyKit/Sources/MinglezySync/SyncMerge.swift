import Foundation
import MinglezyCore

/// Fusion de deux versions d'un même élément modifié sur deux appareils (brief, section 9).
///
/// On compare chaque champ à la dernière version synchronisée (l'ancêtre commun, `base`) :
/// un champ modifié d'un seul côté suit ce côté, et un champ modifié des deux côtés prend la valeur
/// de la modification la plus récente. Le contenu d'une note fait exception : modifié des deux côtés,
/// il n'est jamais écrasé, l'appelant garde les deux versions.
enum SyncMerge {
    struct Outcome: Equatable {
        /// La version fusionnée. Pour un conflit de contenu, le contenu est celui du serveur.
        var fields: SyncFields
        /// Vrai si le contenu d'une note a été modifié des deux côtés avec des résultats différents.
        var hasContentConflict: Bool
    }

    /// Champs qui ne se fusionnent pas : la date de création ne change jamais, la date de modification se déduit.
    private static let metadata: Set<String> = ["createdAt", "updatedAt"]

    /// - Parameters:
    ///   - base: la dernière version synchronisée, sous forme compacte, ou `nil` si on ne l'a jamais vue.
    ///   - local: la version de cet appareil.
    ///   - remote: la version du serveur.
    static func merge(kind: SyncKind, base: SyncFields?, local: SyncFields, remote: SyncFields, baseBlocks: String? = nil) -> Outcome {
        let localUpdated = local.updatedAtMilliseconds
        let remoteUpdated = remote.updatedAtMilliseconds
        let names = Set(local.keys).union(remote.keys).subtracting(metadata)

        var merged = SyncFields()
        var hasContentConflict = false

        for name in names {
            let mine = local[name]
            let theirs = remote[name]
            if mine == theirs {
                merged[name] = mine
                continue
            }
            // Les clés des notes se réunissent : aucune n'est jamais perdue, quel que soit le côté qui a bougé (D97).
            if kind == .noteLock, name == "keys" {
                let ring = NoteKeyRing.merged(NoteKeyRing(text: mine?.textValue), NoteKeyRing(text: theirs?.textValue))
                merged[name] = .text(ring.text)
                continue
            }
            // Sans ancêtre connu, rien ne prouve qu'un côté n'a pas bougé : chaque différence est un conflit.
            let ancestor: SyncValue? = base?[name]
            let mineChanged = base == nil || mine?.compact != ancestor
            let theirsChanged = base == nil || theirs?.compact != ancestor

            switch (mineChanged, theirsChanged) {
            case (false, _):
                merged[name] = theirs
            case (true, false):
                merged[name] = mine
            case (true, true):
                if kind == .note, let baseBlocks, name == "title" || name == "blocks" {
                    // Une note partagée est fusionnée bloc par bloc à partir de sa version commune : deux personnes qui écrivent en même
                    // temps gardent chacune leur texte, sans copie en conflit (décision D113).
                    if name == "title" {
                        merged[name] = lastWriteWins(mine, theirs, localUpdated: localUpdated, remoteUpdated: remoteUpdated)
                    } else if let mineText = mine?.textValue, let theirsText = theirs?.textValue {
                        let result = NoteMerge.merge(
                            base: NoteContent.decode(baseBlocks),
                            local: NoteContent.decode(mineText),
                            remote: NoteContent.decode(theirsText)
                        )
                        merged[name] = .text(NoteContent.encode(NoteContent.normalized(result)))
                    } else {
                        hasContentConflict = true
                        merged[name] = theirs
                    }
                } else if kind.contentFields.contains(name) {
                    hasContentConflict = true
                    merged[name] = theirs
                } else {
                    merged[name] = lastWriteWins(mine, theirs, localUpdated: localUpdated, remoteUpdated: remoteUpdated)
                }
            }
        }

        // Le contenu reste cohérent : le titre et le texte viennent tous deux du serveur, la copie garde les deux du local.
        if hasContentConflict {
            for name in kind.contentFields {
                merged[name] = remote[name]
            }
        }

        merged["createdAt"] = remote["createdAt"] ?? local["createdAt"]
        // Si rien d'ici ne subsiste dans le résultat, la date reste celle du serveur : il n'y a rien à renvoyer.
        merged["updatedAt"] = remote["updatedAt"]
        if merged != remote {
            merged["updatedAt"] = .date(milliseconds: max(localUpdated, remoteUpdated))
        }
        return Outcome(fields: merged, hasContentConflict: hasContentConflict)
    }

    /// La modification la plus récente gagne. À égalité, on départage sur la valeur elle-même,
    /// pour que tous les appareils choisissent la même sans se concerter.
    private static func lastWriteWins(
        _ mine: SyncValue?,
        _ theirs: SyncValue?,
        localUpdated: Int64,
        remoteUpdated: Int64
    ) -> SyncValue? {
        if localUpdated != remoteUpdated {
            return localUpdated > remoteUpdated ? mine : theirs
        }
        return (mine?.sortKey ?? "") >= (theirs?.sortKey ?? "") ? mine : theirs
    }
}
