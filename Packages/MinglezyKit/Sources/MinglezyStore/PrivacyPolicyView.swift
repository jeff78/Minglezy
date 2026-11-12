import MinglezyCore
import MinglezyUI
import SwiftUI

/// La politique de confidentialité, affichée dans l'app depuis l'écran d'abonnement (règle 3.1.2 de l'App Store).
///
/// Elle vit dans l'app plutôt que sur une page web. L'adresse prévue au départ, `minglezy.app`, n'était enregistrée par
/// personne : quiconque l'aurait achetée aurait décidé de ce que montre le lien de l'écran d'abonnement. Le texte reprend
/// `docs/PRIVACY.md`, la version à héberger pour App Store Connect : les deux doivent rester identiques.
///
/// StoreKit la pousse dans la navigation de l'écran d'abonnement : la flèche de retour du système la referme.
public struct PrivacyPolicyView: View {
    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Mise à jour le 12 novembre 2026.", bundle: .module)
                    .font(.footnote)
                    .foregroundStyle(.readableSecondary)
                section(Text("En bref", bundle: .module)) {
                    Text(
                        """
                        Minglezy ne collecte aucune donnée sur toi. Tes notes, tes tâches, tes images et tes fichiers \
                        restent sur ton iPhone et, si tu le veux, dans ton propre espace iCloud.
                        """,
                        bundle: .module
                    )
                }
                section(Text("Sur ton iPhone", bundle: .module)) {
                    Text(
                        """
                        Minglezy enregistre sur ton iPhone les notes, les tâches, les dossiers, les images, les vidéos, les \
                        sons et les fichiers que tu crées ou que tu joins. Elles sont protégées par le chiffrement de \
                        l'iPhone.
                        """,
                        bundle: .module
                    )
                }
                section(Text("Dans iCloud", bundle: .module)) {
                    Text(
                        """
                        Si tu es connecté à iCloud, Minglezy envoie tes données dans ton espace iCloud privé pour que tu les \
                        retrouves sur tes autres appareils. Le texte de tes notes et de tes tâches et le nom de tes dossiers \
                        sont chiffrés de bout en bout, seuls tes appareils peuvent les lire. Minglezy n'a pas de serveur et \
                        n'a aucun accès à tes données. Tu peux couper la synchronisation ou supprimer tes données iCloud à \
                        tout moment dans les réglages de l'app. Tes notes restent alors sur chaque appareil. Les fichiers \
                        joints voyagent aussi, jusqu'à 100 Mo chacun. Un fichier plus gros reste sur l'iPhone qui l'a \
                        ajouté.
                        """,
                        bundle: .module
                    )
                }
                // Section rétablie avec la collaboration (D151) : son texte est dans docs/DECISIONS.md.
                if Collaboration.isEnabled {
                    section(Text("Quand tu partages", bundle: .module)) {
                        Text(
                            """
                            Tu peux partager une note ou un dossier avec d'autres personnes, depuis la feuille de partage \
                            d'iCloud. Ces personnes ont un compte iCloud et Minglezy. Elles voient ce que tu partages, et le \
                            modifient seulement si tu leur en donnes le droit. Leur nom vient d'iCloud, et Minglezy ne le garde \
                            que sur ton iPhone pour te dire qui a fait quoi. Les notifications de modification sont créées sur \
                            ton iPhone, jamais par un serveur. Tu peux retirer quelqu'un ou arrêter le partage à tout moment, ce \
                            qui retire le contenu partagé de l'iPhone de cette personne. Tes notes verrouillées ne se partagent \
                            pas.
                            """,
                            bundle: .module
                        )
                    }
                }
                section(Text("Ce que Minglezy ne fait pas", bundle: .module)) {
                    Text(
                        """
                        Minglezy ne te demande pas de créer un compte, n'affiche aucune publicité, ne te suit pas, ne \
                        mesure pas ton usage et ne partage aucune donnée.
                        """,
                        bundle: .module
                    )
                }
                section(Text("Les autorisations", bundle: .module)) {
                    // Avec la collaboration (D151), le texte parle aussi des notifications de partage.
                    if Collaboration.isEnabled {
                        Text(
                            """
                            Minglezy te demande d'autoriser les notifications seulement quand tu ajoutes ton premier rappel, que \
                            tu partages pour la première fois ou que tu acceptes une première invitation. Les rappels et les \
                            notifications de partage sont programmés sur ton iPhone. L'appareil photo, le micro, tes photos et ta position ne \
                            servent que quand tu ajoutes une photo, une vidéo, un son ou un lieu à une note. Quand tu cherches \
                            un lieu, ta recherche est envoyée à Plans d'Apple. Quand tu ajoutes un lien, Minglezy demande son \
                            titre au site concerné.
                            """,
                            bundle: .module
                        )
                    } else {
                        Text(
                            """
                            Minglezy te demande d'autoriser les notifications seulement quand tu ajoutes ton premier rappel. \
                            Les rappels sont programmés sur ton iPhone. L'appareil photo, le micro, tes photos et ta position ne \
                            servent que quand tu ajoutes une photo, une vidéo, un son ou un lieu à une note. Quand tu cherches \
                            un lieu, ta recherche est envoyée à Plans d'Apple. Quand tu ajoutes un lien, Minglezy demande son \
                            titre au site concerné.
                            """,
                            bundle: .module
                        )
                    }
                    Text(
                        """
                        Le Calendrier n'est lu que sur ton iPhone, pour montrer tes événements avec tes tâches, sans rien y \
                        modifier ni l'envoyer ailleurs. Face ID sert seulement à ouvrir tes notes verrouillées, et Minglezy ne \
                        voit jamais ton visage. La transcription des sons et la lecture du texte des images se font aussi sur \
                        ton iPhone.
                        """,
                        bundle: .module
                    )
                }
                section(Text("Minglezy Plus", bundle: .module)) {
                    Text(
                        """
                        L'abonnement passe par l'App Store et c'est Apple qui le gère. Minglezy sait seulement que ton \
                        abonnement est actif, sans connaître ton identité ni ton moyen de paiement.
                        """,
                        bundle: .module
                    )
                }
                section(Text("Tes droits", bundle: .module)) {
                    Text(
                        """
                        Tes données t'appartiennent. Tu peux les exporter en Markdown et en CSV depuis les réglages, les \
                        modifier ou les supprimer quand tu veux. Supprimer l'app efface ses données de l'iPhone, et \
                        supprimer tes données iCloud les efface d'iCloud.
                        """,
                        bundle: .module
                    )
                }
                section(Text("Contact", bundle: .module)) {
                    Text("Pour toute question sur tes données, écris à app.jeff75080@gmail.com.", bundle: .module)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .navigationTitle(Text("Confidentialité", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("privacy.policy")
    }

    private func section(_ title: Text, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            title
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    NavigationStack {
        PrivacyPolicyView()
    }
}

/// La ligne des Réglages qui ouvre la politique de confidentialité. Elle doit être facile à trouver, pour tout le monde,
/// abonné ou non (règle 5.1.1 d'Apple, D147).
public struct PrivacyPolicyLink: View {
    public init() {}

    public var body: some View {
        NavigationLink {
            PrivacyPolicyView()
        } label: {
            Label {
                Text("Confidentialité", bundle: .module)
            } icon: {
                Image(systemName: "hand.raised")
            }
        }
        .accessibilityIdentifier("settings.privacy")
    }
}

/// La ligne des Réglages qui ouvre les conditions d'utilisation, le contrat de licence standard d'Apple. Comme la politique,
/// elle doit se trouver sans passer par l'écran d'abonnement, pour un abonné aussi (règle 3.1.2 d'Apple). Les conditions
/// sont une page web : la ligne ouvre Safari.
public struct TermsOfServiceLink: View {
    public init() {}

    public var body: some View {
        Link(destination: PlusLinks.termsOfService) {
            Label {
                Text("Conditions d'utilisation", bundle: .module)
            } icon: {
                Image(systemName: "doc.text")
            }
        }
        .tint(.primary)
        .accessibilityIdentifier("settings.terms")
    }
}
