import SwiftUI
import UIKit

/// Fait suivre à la grille du calendrier le doigt qui fait défiler la liste du jour, comme dans TickTick (D104).
///
/// Une `List` ne laisse pas le défilement de ses lignes à un geste SwiftUI, et son défilement ne dit rien quand la liste est trop
/// courte pour défiler. Un second reconnaisseur de geste est donc posé sur le `UIScrollView` qui porte la liste. Il mesure le
/// doigt, sans gêner le défilement. Tant que la grille n'est pas entièrement repliée (vers le haut) ou ouverte (vers le bas), le
/// doigt la replie ou l'ouvre et la liste reste en place. Ensuite, la liste défile normalement.
struct ListFoldDriver: UIViewRepresentable {
    /// La distance de doigt qui replie tout le mois sur la semaine.
    let distance: CGFloat
    /// Où en est la grille : 0 le mois entier, 1 la semaine.
    let progress: CGFloat
    let isEnabled: Bool
    /// La grille suit le doigt : la nouvelle avancée.
    let onChange: (CGFloat) -> Void
    /// Le doigt se lève : vrai si la grille doit finir ouverte, faux si elle doit finir repliée.
    let onEnd: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = ProbeView()
        view.isUserInteractionEnabled = false
        view.onWindow = { [weak coordinator = context.coordinator, weak view] in
            if let view { coordinator?.attach(near: view) }
        }
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let coordinator = context.coordinator
        coordinator.distance = distance
        coordinator.progress = progress
        coordinator.isEnabled = isEnabled
        coordinator.onChange = onChange
        coordinator.onEnd = onEnd
        // La liste n'existe peut-être pas encore au premier passage : on réessaie à chaque mise à jour.
        if coordinator.scrollView == nil {
            DispatchQueue.main.async { [weak view] in
                if let view { coordinator.attach(near: view) }
            }
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.detach()
    }

    /// Une vue sans contenu, posée derrière la liste : elle sert à retrouver le `UIScrollView` voisin.
    final class ProbeView: UIView {
        var onWindow: (() -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { onWindow?() }
        }

        /// La taille de la vue n'est connue qu'après la mise en page : c'est là que la liste voisine peut être reconnue.
        override func layoutSubviews() {
            super.layoutSubviews()
            if window != nil { onWindow?() }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var distance: CGFloat = 0
        var progress: CGFloat = 0
        var isEnabled = true
        var onChange: (CGFloat) -> Void = { _ in }
        var onEnd: (Bool) -> Void = { _ in }
        weak var scrollView: UIScrollView?
        private var pan: UIPanGestureRecognizer?
        private var current: CGFloat = 0
        /// Vrai tant que la liste est tenue en haut par ce geste. UIKit la fait déjà bouger de quelques points avant que ce geste
        /// la ramène : on retient donc qu'elle est partie du haut, au lieu de relire sa position à chaque fois.
        private var holdsTop = false
        private var consumedSomething = false
        /// Vrai si la liste était tout en haut quand le doigt s'est posé, avant que UIKit ne la fasse bouger.
        private var touchStartedAtTop = false

        /// Cherche le `UIScrollView` de la liste parmi les voisins de la vue : on remonte jusqu'au premier parent qui en contient un
        /// qui commence au même endroit et a la même largeur que la vue, derrière la liste. Une autre commence ailleurs : c'est un autre écran.
        func attach(near view: UIView) {
            guard scrollView == nil, view.bounds.height > 1 else { return }
            var ancestor = view.superview
            while let candidate = ancestor {
                if let found = Self.scrollView(in: candidate, matching: view) {
                    let pan = UIPanGestureRecognizer(target: self, action: #selector(handle(_:)))
                    pan.delegate = self
                    found.addGestureRecognizer(pan)
                    self.pan = pan
                    scrollView = found
                    return
                }
                ancestor = candidate.superview
            }
        }

        func detach() {
            if let pan { pan.view?.removeGestureRecognizer(pan) }
            pan = nil
            scrollView = nil
        }

        private static func scrollView(in root: UIView, matching probe: UIView) -> UIScrollView? {
            let target = probe.convert(probe.bounds, to: nil)
            for subview in root.subviews where subview !== probe {
                if let scrollView = subview as? UIScrollView {
                    let frame = scrollView.convert(scrollView.bounds, to: nil)
                    // La liste continue sous la barre d'onglets : elle peut être plus haute que la sonde, jamais plus basse.
                    if abs(frame.minY - target.minY) < 2, abs(frame.width - target.width) < 2, frame.height >= target.height - 2 {
                        return scrollView
                    }
                }
                if let scrollView = Self.scrollView(in: subview, matching: probe) { return scrollView }
            }
            return nil
        }

        @objc private func handle(_ pan: UIPanGestureRecognizer) {
            guard let scrollView else { return }
            switch pan.state {
            case .began, .changed:
                let top = -scrollView.adjustedContentInset.top
                if pan.state == .began {
                    current = progress
                    holdsTop = touchStartedAtTop || scrollView.contentOffset.y <= top + 1
                    consumedSomething = false
                }
                // On ne garde que le déplacement depuis le dernier passage. Le premier événement n'en a pas.
                let delta = pan.translation(in: scrollView).y
                pan.setTranslation(.zero, in: scrollView)
                guard delta != 0 else { return }
                // Pendant qu'une tâche est soulevée pour être rangée ou déposée, la mise en page ne doit pas bouger : elle annulerait
                // le glissement (D102).
                let lifted = (scrollView as? UICollectionView)?.hasActiveDrag ?? false
                guard isEnabled, distance > 0, !lifted else { return }
                let atTop = holdsTop || scrollView.contentOffset.y <= top + 1
                if atTop, (delta < 0 && current < 1) || (delta > 0 && current > 0) {
                    current = min(1, max(0, current - delta / distance))
                    holdsTop = true
                    consumedSomething = true
                    if scrollView.contentOffset.y != top {
                        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: top), animated: false)
                    }
                    onChange(current)
                } else {
                    // La grille est au bout : la liste défile normalement.
                    holdsTop = false
                }
            case .ended, .cancelled, .failed:
                guard consumedSomething else { return }
                // Un geste vif finit le mouvement, un geste lent s'arrête à la moitié.
                let velocity = pan.velocity(in: scrollView).y
                let projected = current - velocity * 0.12 / max(distance, 1)
                holdsTop = false
                consumedSomething = false
                onEnd(projected < 0.5)
            default:
                break
            }
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }

        /// Le doigt se pose : on retient où est la liste. Quand elle est assez longue pour défiler, UIKit l'a déjà fait bouger de
        /// quelques points quand ce geste commence, et la position lue alors ne dit plus d'où elle partait.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            if let scrollView {
                touchStartedAtTop = scrollView.contentOffset.y <= -scrollView.adjustedContentInset.top + 1
            }
            return true
        }

        /// Un balayage nettement de côté sur une ligne reste aux actions de la ligne. Tout le reste compte, même un geste très lent
        /// dont la vitesse mesurée au départ est nulle.
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer, let view = pan.view else { return true }
            let translation = pan.translation(in: view)
            return abs(translation.x) <= abs(translation.y) * 1.5
        }
    }
}
