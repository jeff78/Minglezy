import Foundation

/// Le verrouillage des notes (décisions D94 et D95).
enum NoteLockFeature {
    /// Les menus qui verrouillent une note ne sont montrés que dans les versions de développement. Ils le seront pour tous quand le
    /// jalon 4 aura chiffré les pièces jointes et traité les tâches : avant, un cadenas ferait croire à une protection incomplète.
    static var isVisible: Bool {
        #if DEBUG
            true
        #else
            false
        #endif
    }
}
