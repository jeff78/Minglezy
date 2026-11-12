#if DEBUG
    import ObjectiveC
    import UIKit

    /// Montre chaque appui de doigt par un rond, pour les vidéos de la fiche App Store (D166).
    ///
    /// Une vidéo d'aperçu où l'écran réagit tout seul ne se comprend pas : on veut voir où le doigt touche. Le simulateur n'enregistre
    /// que l'écran de l'appareil, sans ses propres marques de toucher, donc l'app les dessine elle-même. Les appuis fabriqués par
    /// XCUITest passent par `UIWindow.sendEvent` comme de vrais doigts, ce qui permet de les voir tous au même endroit.
    ///
    /// Réservé aux versions de développement, et à l'argument de lancement `-show-touches` : jamais dans l'app publiée (D47).
    @MainActor
    enum TouchIndicator {
        private static var installed = false

        static func installIfRequested() {
            guard TestLaunch.contains("-show-touches"), !installed else { return }
            installed = true
            guard
                let original = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.sendEvent(_:))),
                let replacement = class_getInstanceMethod(UIWindow.self, #selector(UIWindow.minglezyShowingTouches(_:)))
            else { return }
            method_exchangeImplementations(original, replacement)
        }
    }

    extension UIWindow {
        /// Après l'échange des méthodes, c'est ce nom qui appelle le vrai `sendEvent`.
        @objc fileprivate func minglezyShowingTouches(_ event: UIEvent) {
            minglezyShowingTouches(event)
            guard event.type == .touches, let touches = event.allTouches else { return }
            // Le clavier est dessiné par le système dans sa propre fenêtre : on n'y touche pas.
            let name = String(describing: type(of: self))
            guard !name.contains("Keyboard"), !name.contains("TextEffects") else { return }
            for touch in touches where touch.window === self {
                TouchIndicatorLayer.layer(in: self).update(touch)
            }
        }
    }

    /// La couche transparente qui porte les ronds d'une fenêtre. Elle laisse passer tous les touchers et se cache de VoiceOver
    /// et de XCUITest.
    @MainActor
    private final class TouchIndicatorLayer: UIView {
        private static let size: CGFloat = 54
        private var dots: [ObjectIdentifier: UIView] = [:]

        static func layer(in window: UIWindow) -> TouchIndicatorLayer {
            let layer: TouchIndicatorLayer
            if let existing = window.subviews.last(where: { $0 is TouchIndicatorLayer }) as? TouchIndicatorLayer {
                layer = existing
            } else {
                layer = TouchIndicatorLayer(frame: window.bounds)
                layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                layer.isUserInteractionEnabled = false
                layer.isAccessibilityElement = false
                layer.accessibilityElementsHidden = true
                window.addSubview(layer)
            }
            // Au-dessus de tout ce que la fenêtre a présenté depuis (feuilles, alertes).
            window.bringSubviewToFront(layer)
            return layer
        }

        func update(_ touch: UITouch) {
            let key = ObjectIdentifier(touch)
            let point = touch.location(in: self)
            switch touch.phase {
            case .began:
                let dot = makeDot()
                dot.center = point
                dot.transform = CGAffineTransform(scaleX: 0.6, y: 0.6)
                dot.alpha = 0
                addSubview(dot)
                dots[key] = dot
                UIView.animate(withDuration: 0.1) {
                    dot.transform = .identity
                    dot.alpha = 1
                }
            case .moved:
                dots[key]?.center = point
            case .ended, .cancelled:
                guard let dot = dots.removeValue(forKey: key) else { return }
                dot.center = point
                // Un appui de test dure un instant : le rond reste un peu, puis s'élargit en s'effaçant.
                UIView.animate(withDuration: 0.45, delay: 0.15, options: [.curveEaseOut]) {
                    dot.transform = CGAffineTransform(scaleX: 1.5, y: 1.5)
                    dot.alpha = 0
                } completion: { _ in
                    dot.removeFromSuperview()
                }
            default:
                break
            }
        }

        private func makeDot() -> UIView {
            let dot = UIView(frame: CGRect(x: 0, y: 0, width: Self.size, height: Self.size))
            dot.isUserInteractionEnabled = false
            dot.layer.cornerRadius = Self.size / 2
            // Gris clair translucide avec un contour sombre : lisible sur un fond clair comme sur un fond sombre.
            dot.backgroundColor = UIColor(white: 0.92, alpha: 0.55)
            dot.layer.borderWidth = 2
            dot.layer.borderColor = UIColor(white: 0.2, alpha: 0.55).cgColor
            dot.layer.shadowColor = UIColor.black.cgColor
            dot.layer.shadowOpacity = 0.25
            dot.layer.shadowRadius = 4
            dot.layer.shadowOffset = CGSize(width: 0, height: 2)
            return dot
        }
    }
#endif
