import Foundation

/// Un modèle de départ proposé au premier lancement (brief, section 6).
///
/// Un modèle crée seulement quelques dossiers et une note d'exemple. Il se choisit
/// ou s'ignore, et tout ce qu'il crée se modifie ou se supprime comme le reste.
public enum StarterTemplate: String, CaseIterable, Sendable, Identifiable {
    case personal
    case studies
    case work
    case projects
    case empty

    public var id: String { rawValue }

    /// Ce que le modèle crée.
    public struct Plan: Sendable, Equatable {
        public var folders: [String]
        /// Titre et blocs de la note d'exemple, `nil` pour l'espace vide.
        public var exampleNote: (title: String, blocks: [NoteBlock])?

        public static func == (lhs: Plan, rhs: Plan) -> Bool {
            lhs.folders == rhs.folders && lhs.exampleNote?.title == rhs.exampleNote?.title
        }
    }

    /// Les textes sont pris dans la langue de l'app au moment où le modèle est créé. Les dossiers et la note
    /// deviennent ensuite des données de l'utilisateur et ne changent plus de langue.
    public var plan: Plan {
        switch self {
        case .personal:
            Plan(
                folders: [
                    String(localized: "Maison", bundle: .minglezyCore),
                    String(localized: "Santé", bundle: .minglezyCore),
                    String(localized: "Loisirs", bundle: .minglezyCore),
                ],
                exampleNote: Self.example(
                    intro: String(localized: "Voici ta note d'exemple, tout est à toi.", bundle: .minglezyCore)
                )
            )
        case .studies:
            Plan(
                folders: [
                    String(localized: "Cours", bundle: .minglezyCore),
                    String(localized: "Révisions", bundle: .minglezyCore),
                    String(localized: "Examens", bundle: .minglezyCore),
                ],
                exampleNote: Self.example(
                    intro: String(localized: "Voici ta note d'exemple, parfaite pour une fiche de cours.", bundle: .minglezyCore)
                )
            )
        case .work:
            Plan(
                folders: [
                    String(localized: "Réunions", bundle: .minglezyCore),
                    String(localized: "Documents", bundle: .minglezyCore),
                    String(localized: "À suivre", bundle: .minglezyCore),
                ],
                exampleNote: Self.example(
                    intro: String(localized: "Voici ta note d'exemple, à garder pour un compte rendu de réunion.", bundle: .minglezyCore)
                )
            )
        case .projects:
            Plan(
                folders: [
                    String(localized: "Clients", bundle: .minglezyCore),
                    String(localized: "Idées", bundle: .minglezyCore),
                    String(localized: "Projets", bundle: .minglezyCore),
                ],
                exampleNote: Self.example(
                    intro: String(
                        localized: "Voici ta note d'exemple, à garder pour le cahier des charges d'un projet.",
                        bundle: .minglezyCore
                    )
                )
            )
        case .empty:
            Plan(folders: [], exampleNote: nil)
        }
    }

    /// La note d'exemple, qui montre ce que l'éditeur sait faire.
    private static func example(intro: String) -> (title: String, blocks: [NoteBlock]) {
        (
            String(localized: "Bienvenue dans Minglezy", bundle: .minglezyCore),
            [
                NoteBlock(kind: .paragraph, text: intro),
                NoteBlock(kind: .heading, text: String(localized: "Ce que tu peux faire", bundle: .minglezyCore)),
                NoteBlock(
                    kind: .bullet,
                    text: String(localized: "Écrire des titres, des listes et des cases à cocher.", bundle: .minglezyCore)
                ),
                NoteBlock(
                    kind: .bullet,
                    text: String(localized: "Ajouter une photo depuis le menu en haut à droite.", bundle: .minglezyCore)
                ),
                NoteBlock(kind: .bullet, text: String(localized: "Ranger la note dans un dossier.", bundle: .minglezyCore)),
                NoteBlock(kind: .checkbox, text: String(localized: "Cocher cette ligne pour voir ce que ça fait", bundle: .minglezyCore)),
                NoteBlock(
                    kind: .paragraph,
                    text: String(
                        localized: "Quand tu n'en as plus besoin, supprime cette note. Tu la retrouveras dans la corbeille pendant trente jours.",
                        bundle: .minglezyCore
                    )
                ),
            ]
        )
    }
}
