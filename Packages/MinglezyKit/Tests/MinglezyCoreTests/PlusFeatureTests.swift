import Testing

@testable import MinglezyCore

/// Les fonctions réservées à Minglezy Plus (décision D127).
@Suite("Fonctions Plus")
struct PlusFeatureTests {
    @Test("Sans abonnement, le verrou, les dossiers intelligents et la recherche dans les images sont fermés")
    func closedWithoutPlus() async {
        let free = ManualEntitlements(active: false)
        #expect(await free.canUse(.noteLock) == false)
        #expect(await free.canUse(.smartFolders) == false)
        #expect(await free.canUse(.attachmentTextSearch) == false)
    }

    @Test("Avec Plus, tout est ouvert")
    func openWithPlus() async {
        let plus = ManualEntitlements(active: true)
        for feature in PlusFeature.allCases {
            #expect(await plus.canUse(feature), "\(feature)")
        }
    }

    @Test("La collaboration n'est pas encore réservée : elle n'a pas été essayée avec deux iPhone")
    func collaborationIsNotYetEnforced() async {
        // Si ce test échoue, c'est que `PlusFeature.enforced` a changé : vérifie D127 avant de mettre à jour le test.
        #expect(!PlusFeature.enforced.contains(.collaboration))
        #expect(await ManualEntitlements(active: false).canUse(.collaboration))
    }

    @Test("Une fois réservée, la collaboration demande Plus, comme les autres")
    func collaborationWhenEnforced() async {
        let everything = Set(PlusFeature.allCases)
        #expect(await ManualEntitlements(active: false).canUse(.collaboration, enforcing: everything) == false)
        #expect(await ManualEntitlements(active: true).canUse(.collaboration, enforcing: everything))
    }

    @Test("Une fonction qui n'est pas réservée reste ouverte sans abonnement")
    func unenforcedStaysOpen() async {
        let free = ManualEntitlements(active: false)
        #expect(await free.canUse(.noteLock, enforcing: []))
        #expect(await free.canUse(.smartFolders, enforcing: []))
    }

    @Test("Quand l'abonnement s'arrête, les fonctions se referment aussitôt, et se rouvrent à la reprise")
    func followsTheSubscription() async {
        let entitlements = ManualEntitlements(active: true)
        #expect(await entitlements.canUse(.smartFolders))
        entitlements.set(false)
        #expect(await entitlements.canUse(.smartFolders) == false)
        entitlements.set(true)
        #expect(await entitlements.canUse(.smartFolders))
    }

    @Test("Sans le service d'abonnement, rien de réservé ne s'ouvre")
    func noEntitlementsMeansClosed() async {
        #expect(await NoEntitlements().canUse(.noteLock) == false)
    }
}

/// Les trois fonctions de tâches de Minglezy Plus (décision D128).
@Suite("Fonctions Plus pour les tâches")
struct TaskPlusFeatureTests {
    @Test("Les rappels en plus, les listes intelligentes de tâches et les blocs de temps sont réservés")
    func enforced() {
        #expect(PlusFeature.enforced.contains(.extraReminders))
        #expect(PlusFeature.enforced.contains(.smartTaskFilters))
        #expect(PlusFeature.enforced.contains(.timeBlocks))
    }

    @Test("Sans abonnement elles sont fermées, avec Plus elles sont ouvertes")
    func gating() async {
        let free = ManualEntitlements(active: false)
        let plus = ManualEntitlements(active: true)
        for feature in [PlusFeature.extraReminders, .smartTaskFilters, .timeBlocks] {
            #expect(await free.canUse(feature) == false, "\(feature)")
            #expect(await plus.canUse(feature), "\(feature)")
        }
    }

    @Test("V1 : la collaboration et l'historique des notes partagées ne sont pas vendus (D151)")
    func collaborationLeftOutOfV1() {
        // `Collaboration.isEnabled` est fermé sauf dans les tests d'interface : on ne le bascule pas ici, d'autres tests lisent
        // `enforced` en même temps.
        #expect(Collaboration.isEnabled == false)
        let notEnforced = Set(PlusFeature.allCases).subtracting(PlusFeature.enforced)
        #expect(notEnforced == [.collaboration, .noteVersions])
    }
}

/// Les fonctions de notes ajoutées à Minglezy Plus par D129.
@Suite("Fonctions Plus des notes (D129)")
struct NotePlusFeatureTests {
    @Test("Les calculs, les graphiques et la transcription sont réservés, fermés sans Plus et ouverts avec")
    func gating() async {
        let free = ManualEntitlements(active: false)
        let plus = ManualEntitlements(active: true)
        for feature in [PlusFeature.calculations, .graphs, .transcription] {
            #expect(PlusFeature.enforced.contains(feature), "\(feature)")
            #expect(await free.canUse(feature) == false, "\(feature)")
            #expect(await plus.canUse(feature), "\(feature)")
        }
    }
}
