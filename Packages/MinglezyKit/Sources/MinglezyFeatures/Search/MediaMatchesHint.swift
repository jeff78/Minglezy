import SwiftUI

/// Dit que des notes contiennent le mot cherché dans une image ou un PDF, sans les montrer : cette recherche est réservée
/// à Minglezy Plus (décision D127).
struct MediaMatchesHint: View {
    var body: some View {
        Text("Des notes contiennent ce mot dans une image ou dans un PDF.", bundle: .module)
            .foregroundStyle(.readableSecondary)
            .accessibilityIdentifier("search.mediaHint")
    }
}

/// Ouvre l'écran d'abonnement depuis l'indice de `MediaMatchesHint`.
struct MediaMatchesButton: View {
    let gate: PlusGate

    var body: some View {
        Button {
            gate.present()
        } label: {
            Text("Les retrouver avec Minglezy Plus", bundle: .module)
        }
        .accessibilityIdentifier("search.mediaPlus")
    }
}
