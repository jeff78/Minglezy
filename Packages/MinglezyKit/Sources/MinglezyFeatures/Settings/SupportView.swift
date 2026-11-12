import MinglezyCore
import MinglezyUI
import SwiftUI

/// L'aide et le contact, ouverts depuis les réglages (D157).
///
/// Elle vit dans l'app plutôt que sur le site : le site n'a pas encore d'adresse définitive, et un lien vers une page absente
/// ferait une app moins fiable. Le texte est celui de la page d'aide du site (`/<langue>/support/`), dont le générateur
/// (`Scripts/build_site.py`) le lit dans le catalogue de cette bibliothèque : l'app est la source, le site la copie.
/// Les noms des réglages cités viennent des mêmes chaînes que l'écran qui les affiche.
public struct SupportView: View {
    /// L'adresse de contact, la même que dans la politique de confidentialité.
    static let address = "app.jeff75080@gmail.com"

    @Environment(\.openURL) private var openURL
    @State private var mailUnavailable = false

    public init() {}

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Une question, un problème ou une idée sur Minglezy ? Écris à app.jeff75080@gmail.com.", bundle: .module)
                        .textSelection(.enabled)
                    Button(action: writeEmail) {
                        Text("Écrire un e-mail", bundle: .module)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("support.write")
                }
                section(Text("Pour t'aider plus vite", bundle: .module)) {
                    Text(
                        """
                        Dis-moi le modèle de ton iPhone, ta version d'iOS, la version de Minglezy et ce que tu as vu à \
                        l'écran.
                        """,
                        bundle: .module
                    )
                }
                section(Text("Questions fréquentes", bundle: .module)) {
                    VStack(alignment: .leading, spacing: 0) {
                        faq(
                            Text("Comment gérer ou arrêter mon abonnement ?", bundle: .module),
                            Text(
                                """
                                Ouvre \(settings) sur ton iPhone, touche ton nom, puis Abonnements, et choisis Minglezy Plus. C'est \
                                Apple qui gère l'abonnement, et rien de ce que tu as créé ne disparaît si tu l'arrêtes.
                                """,
                                bundle: .module
                            )
                        )
                        faq(
                            Text("Comment restaurer mes achats ?", bundle: .module),
                            Text(
                                """
                                Dans Minglezy, ouvre \(settings) depuis le menu … de l'onglet \(notes), puis touche \(restore).
                                """,
                                bundle: .module
                            )
                        )
                        faq(
                            Text("Comment exporter mes notes ?", bundle: .module),
                            Text(
                                """
                                Ouvre \(settings) depuis le menu … de l'onglet \(notes), puis choisis \(exportName). Tu reçois un \
                                fichier ZIP avec tes notes en Markdown et tes tâches en CSV.
                                """,
                                bundle: .module
                            )
                        )
                        faq(
                            Text("Comment supprimer mes données ?", bundle: .module),
                            Text(
                                """
                                Supprimer l'app efface ses données de ton iPhone. Pour effacer aussi celles d'iCloud, ouvre \
                                \(settings) depuis le menu … de l'onglet \(notes), puis choisis \(icloudDelete).
                                """,
                                bundle: .module
                            )
                        )
                        faq(
                            Text("Mes notes ne se synchronisent pas, que faire ?", bundle: .module),
                            Text(
                                """
                                Vérifie que tu es connecté à iCloud sur ton iPhone. Ouvre \(settings) depuis le menu … de l'onglet \
                                \(notes) et vérifie que \(sync) est allumé. Sans réseau, tout reste sur ton iPhone et part dès que \
                                la connexion revient.
                                """,
                                bundle: .module
                            )
                        )
                        faq(
                            Text("Comment retrouver une note supprimée ?", bundle: .module),
                            Text(
                                """
                                Ouvre l'onglet \(folders), descends tout en bas de la liste et touche \(trash). Les notes, les \
                                tâches et les dossiers supprimés depuis moins de 30 jours y sont, et tu peux les restaurer.
                                """,
                                bundle: .module
                            )
                        )
                        faq(
                            Text("Que faire si j'oublie le mot de passe d'une note verrouillée ?", bundle: .module),
                            Text(
                                """
                                Personne ne peut lire une note verrouillée sans son mot de passe, pas même moi, et c'est ce qui la \
                                protège. Si tu as activé Face ID ou Touch ID pour tes notes verrouillées, utilise-le, il ouvre la \
                                note sans taper le mot de passe.
                                """,
                                bundle: .module
                            )
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .navigationTitle(Text("Aide et contact de Minglezy", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .alert(
            Text(
                "Aucune messagerie n'est prête sur cet iPhone. L'adresse est copiée, colle-la dans une autre app pour écrire.",
                bundle: .module
            ),
            isPresented: $mailUnavailable
        ) {}
        .accessibilityIdentifier("support")
    }

    // MARK: - Les noms que l'app affiche

    private var settings: String { String(localized: "Réglages", bundle: .module) }
    private var notes: String { String(localized: "Notes", bundle: .module) }
    private var folders: String { String(localized: "Dossiers", bundle: .module) }
    private var restore: String { String(localized: "Restaurer les achats", bundle: .module) }
    private var exportName: String { String(localized: "Exporter mes notes et mes tâches", bundle: .module) }
    private var icloudDelete: String { String(localized: "Supprimer mes données iCloud", bundle: .module) }
    private var sync: String { String(localized: "Synchroniser avec iCloud", bundle: .module) }
    private var trash: String { String(localized: "Suppressions récentes", bundle: .module) }

    // MARK: - Écrire

    /// Un e-mail déjà adressé, avec un sujet et un modèle dans la langue de l'app. Sans messagerie, l'adresse est copiée.
    private func writeEmail() {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = Self.address
        components.queryItems = [
            URLQueryItem(name: "subject", value: String(localized: "Aide pour Minglezy", bundle: .module)),
            URLQueryItem(
                name: "body",
                value: String(
                    localized: "Modèle de mon iPhone\n\nVersion d'iOS\n\nVersion de Minglezy\n\nCe que j'ai vu à l'écran\n\n",
                    bundle: .module
                )
            ),
        ]
        guard let url = components.url else { return }
        openURL(url) { accepted in
            if !accepted {
                UIPasteboard.general.string = Self.address
                mailUnavailable = true
            }
        }
    }

    // MARK: - Mise en page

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

    /// Une question qui se déplie sur sa réponse.
    private func faq(_ question: Text, _ answer: Text) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            DisclosureGroup {
                answer
                    .font(.body)
                    .foregroundStyle(.readableSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                    .fixedSize(horizontal: false, vertical: true)
            } label: {
                question
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .padding(.vertical, 8)
            }
            .tint(.secondary)
            Divider()
        }
    }
}

#Preview {
    NavigationStack {
        SupportView()
    }
}

/// La ligne des réglages qui ouvre l'aide et le contact.
struct SupportLink: View {
    var body: some View {
        NavigationLink {
            SupportView()
        } label: {
            Label {
                Text("Aide et contact de Minglezy", bundle: .module)
            } icon: {
                Image(systemName: "questionmark.circle")
            }
        }
        .accessibilityIdentifier("settings.support")
    }
}
