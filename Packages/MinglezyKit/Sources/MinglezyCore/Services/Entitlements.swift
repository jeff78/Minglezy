import Foundation

/// La seule source de vérité sur Minglezy Plus. Les fonctionnalités l'interrogent, jamais StoreKit directement,
/// pour pouvoir réserver une fonction à Plus sans refonte et tester sans achat.
public protocol EntitlementProviding: Sendable {
    /// Vrai si un abonnement Minglezy Plus est actif en ce moment.
    func isPlusActive() async -> Bool

    /// L'état actuel, puis chaque changement (achat, renouvellement, expiration, remboursement).
    func updates() -> AsyncStream<Bool>

    /// Redemande à l'App Store les achats de l'utilisateur (exigence 3.1.2 de l'App Store).
    func restorePurchases() async throws
}

/// Les fonctions réservées à Minglezy Plus (décision D127). Chaque fonction se gate par une **nouvelle action** : une chose déjà
/// créée reste lisible, ouvrable et exportable quand l'abonnement s'arrête (brief, section 12).
public enum PlusFeature: String, CaseIterable, Sendable, Hashable {
    /// Commencer à partager une note ou un dossier. Voir un partage existant, y écrire et mentionner restent libres, et une
    /// personne invitée n'a jamais besoin de Plus.
    case collaboration
    /// Verrouiller une nouvelle note. Ouvrir, reverrouiller, retirer le verrou, changer le mot de passe et Face ID restent libres.
    case noteLock
    /// Créer un dossier intelligent et changer ses critères. Un dossier intelligent existant s'ouvre, se renomme et se supprime.
    case smartFolders
    /// Retrouver une note par le texte lu dans une image, un scan ou un PDF. Le texte continue d'être lu sans Plus,
    /// pour qu'il serve dès l'abonnement.
    case attachmentTextSearch
    /// Poser un deuxième rappel sur une tâche, jusqu'à cinq (D128). Le premier rappel reste libre, et les rappels déjà posés
    /// sonnent, se modifient et se retirent sans abonnement.
    case extraReminders
    /// Créer une liste intelligente de tâches et changer ses critères (D128). Une liste existante s'ouvre, se renomme et se supprime.
    case smartTaskFilters
    /// Donner une heure de début et une durée à une tâche, et poser un rappel « avant » (D128). Voir les événements du Calendrier d'Apple
    /// dans l'agenda reste libre. Une tâche qui a déjà une heure garde sa lecture et sa modification.
    case timeBlocks
    /// Créer une répétition personnalisée ou la changer (D145) : un intervalle, des jours choisis, une fin. Les répétitions
    /// simples restent libres. Une tâche qui a déjà une répétition personnalisée revient toujours, et on peut la retirer.
    case customRecurrence
    /// Écrire le résultat d'un nouveau calcul ou d'une équation dans une note (D129). Les résultats déjà écrits se recalculent toujours.
    case calculations
    /// Créer un graphique et changer sa fonction (D129). Un graphique existant se voit, se supprime et s'exporte.
    case graphs
    /// Transcrire un son (D129). Une transcription déjà faite se lit, se copie, s'insère, s'efface, et la recherche la trouve.
    case transcription
    /// Voir et restaurer les anciennes versions d'une note partagée (D129). Elles sont gardées même sans Plus.
    case noteVersions

    /// Les fonctions réellement réservées à Plus. **`collaboration` n'y est pas encore** : elle n'a jamais été essayée avec deux
    /// iPhone (D113), et on ne fait pas payer une fonction qu'on n'a pas vérifiée. L'ajouter ici suffit à la réserver, à la
    /// montrer sur l'écran d'abonnement et à faire passer ses tests.
    public static var enforced: Set<PlusFeature> {
        var features: Set<PlusFeature> = [
            .noteLock, .smartFolders, .attachmentTextSearch, .extraReminders, .smartTaskFilters, .timeBlocks,
            .customRecurrence, .calculations, .graphs, .transcription,
        ]
        // L'historique des versions ne s'ouvre que depuis une note partagée : sans collaboration (V1, D151), on ne le vend pas.
        if Collaboration.isEnabled { features.insert(.noteVersions) }
        return features
    }
}

extension EntitlementProviding {
    /// Vrai si la fonction est ouverte à cet utilisateur : elle n'est pas réservée, ou Plus est actif.
    /// - Parameter enforced: les fonctions réservées. Seuls les tests en changent la valeur.
    public func canUse(_ feature: PlusFeature, enforcing enforced: Set<PlusFeature> = PlusFeature.enforced) async -> Bool {
        guard enforced.contains(feature) else { return true }
        return await isPlusActive()
    }
}

/// Sans abonnement. Valeur par défaut des aperçus et des tests.
public struct NoEntitlements: EntitlementProviding {
    public init() {}
    public func isPlusActive() async -> Bool { false }
    public func updates() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            continuation.yield(false)
            continuation.finish()
        }
    }
    public func restorePurchases() async throws {}
}

/// Un état Plus fixé à la main, pour les tests et les parcours d'interface (`-fake-plus`).
public final class ManualEntitlements: EntitlementProviding {
    private let broadcaster: ValueBroadcaster<Bool>

    public init(active: Bool) {
        broadcaster = ValueBroadcaster(initial: active)
    }

    public func set(_ active: Bool) {
        broadcaster.send(active)
    }

    public func isPlusActive() async -> Bool { broadcaster.current }
    public func updates() -> AsyncStream<Bool> { broadcaster.updates() }
    public func restorePurchases() async throws {}
}
