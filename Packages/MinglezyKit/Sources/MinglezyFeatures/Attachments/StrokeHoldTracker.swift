import UIKit

/// Observe le doigt posé sur la toile, sans jamais intervenir : il note si le doigt est resté immobile à la fin du trait.
/// C'est le geste « garder le doigt posé pour redresser » d'Apple Notes et de Markup (décision D88).
///
/// Ce n'est pas une vraie reconnaissance de geste : il ne passe jamais à « reconnu », ne retient aucun toucher et laisse
/// PencilKit tracer comme si de rien n'était.
final class StrokeHoldTracker: UIGestureRecognizer, UIGestureRecognizerDelegate {
    /// Combien de temps le doigt doit rester immobile à la fin du trait, en secondes.
    static let holdDuration: TimeInterval = 0.5
    /// Un doigt qui bouge de moins que cela, en points, est considéré comme immobile.
    static let stillRadius: CGFloat = 5

    /// Vrai si le dernier trait s'est terminé doigt immobile.
    private(set) var lastEndedHeld = false
    /// Quand le dernier trait s'est terminé, en secondes depuis le démarrage de l'iPhone (`systemUptime`).
    private(set) var lastEndTime: TimeInterval = 0

    private var anchor: CGPoint = .zero
    private var anchorTime: TimeInterval = 0
    private var isTracking = false

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    /// Enregistre la fin d'un trait. Les toucher réels passent par ici, et les tests aussi.
    func markEnded(held: Bool, at time: TimeInterval) {
        lastEndedHeld = held
        lastEndTime = time
    }

    /// À appeler une fois le trait redressé : le même geste ne redresse pas deux traits.
    func consume() {
        lastEndedHeld = false
    }

    // MARK: - Touchers

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard (event.allTouches?.count ?? 1) == 1, let touch = touches.first else {
            isTracking = false
            return
        }
        anchor = touch.location(in: view)
        anchorTime = event.timestamp
        isTracking = true
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard isTracking, (event.allTouches?.count ?? 1) == 1, let touch = touches.first else {
            isTracking = false
            return
        }
        let point = touch.location(in: view)
        if hypot(point.x - anchor.x, point.y - anchor.y) > Self.stillRadius {
            anchor = point
            anchorTime = event.timestamp
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if isTracking {
            markEnded(held: event.timestamp - anchorTime >= Self.holdDuration, at: event.timestamp)
        }
        isTracking = false
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        isTracking = false
        markEnded(held: false, at: event.timestamp)
        state = .failed
    }

    override func reset() {
        isTracking = false
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        true
    }
}
