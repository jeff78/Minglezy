import MinglezyCore
import MinglezyStore
import SwiftUI

extension View {
    /// Présente l'écran d'abonnement. Il n'apparaît que sur demande : quand l'utilisateur touche une fonction Plus
    /// ou depuis les réglages, jamais avant la première note.
    func plusPaywall(isPresented: Binding<Bool>, services: AppServices) -> some View {
        sheet(isPresented: isPresented) {
            PlusSubscriptionView(showsAI: services.taskExtractor.availability != .deviceNotEligible) {
                // Un achat réussi : on relit les droits pour que les fonctions Plus s'ouvrent aussitôt.
                _ = await services.entitlements.isPlusActive()
            }
        }
    }
}
