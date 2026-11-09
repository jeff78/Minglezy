import MinglezyCore
import MinglezyUI
import SwiftUI

/// Les calculs dans une note, réservés à Minglezy Plus (décision D129). Sans abonnement, un « = » tapé reste ce qu'on a tapé, et une
/// phrase discrète le dit, sans couper la frappe ni ouvrir l'écran d'abonnement. Les résultats déjà écrits se recalculent toujours.
extension NoteEditorContent {
    /// Dit à l'éditeur si un nouveau calcul peut écrire son résultat, d'après le dernier état connu de l'abonnement.
    func updateCalculationAccess() {
        let allowed = plusGate.allows(.calculations)
        model.controller.allowsNewCalculations = allowed
        if allowed { showsCalculationHint = false }
        model.controller.onCalculationBlocked = { calculationBlocked() }
    }

    /// Un calcul vient d'être refusé. Les droits sont relus d'abord : juste après le lancement, l'état de l'abonnement n'est peut-être
    /// pas encore connu, et un abonné ne doit pas voir la phrase.
    private func calculationBlocked() {
        Task {
            if await services.entitlements.canUse(.calculations) {
                model.controller.allowsNewCalculations = true
                model.controller.completeCalculationAtCaret()
            } else if !calculationHintWasShown {
                calculationHintWasShown = true
                withAnimation { showsCalculationHint = true }
            }
        }
    }

    @ViewBuilder
    var calculationHint: some View {
        if showsCalculationHint {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "function")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Les calculs font partie de Minglezy Plus.", bundle: .module)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    // Après un abonnement, le calcul refusé s'écrit sans retaper le signe.
                    plusGate.present(replaying: { model.controller.completeCalculationAtCaret() })
                } label: {
                    Text("Voir Minglezy Plus", bundle: .module)
                        .fontWeight(.semibold)
                }
                .accessibilityIdentifier("note.calc.plus")
                Button {
                    withAnimation { showsCalculationHint = false }
                } label: {
                    Image(systemName: "xmark")
                }
                .accessibilityLabel(Text("Masquer", bundle: .module))
                .accessibilityIdentifier("note.calc.dismiss")
            }
            .font(.footnote)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.fill.tertiary, in: .rect(cornerRadius: 10))
            .padding(.horizontal, 16)
            .padding(.bottom, 6)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("note.calc.hint")
            .transition(.opacity)
        }
    }
}
