import Foundation

/// Un modèle de départ proposé au premier lancement (brief, section 6).
///
/// Un modèle crée seulement quelques dossiers ou projets et une note d'exemple. Il se choisit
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
        public var projects: [String]
        /// Titre et blocs de la note d'exemple, `nil` pour l'espace vide.
        public var exampleNote: (title: String, blocks: [NoteBlock])?

        public static func == (lhs: Plan, rhs: Plan) -> Bool {
            lhs.folders == rhs.folders && lhs.projects == rhs.projects && lhs.exampleNote?.title == rhs.exampleNote?.title
        }
    }

    public var plan: Plan {
        switch self {
        case .personal:
            Plan(
                folders: ["Maison", "Santé", "Loisirs"],
                projects: [],
                exampleNote: Self.example(intro: "Voici ta note d'exemple, tout est à toi.")
            )
        case .studies:
            Plan(
                folders: ["Cours", "Révisions", "Examens"],
                projects: [],
                exampleNote: Self.example(intro: "Voici ta note d'exemple, parfaite pour une fiche de cours.")
            )
        case .work:
            Plan(
                folders: ["Réunions", "Documents", "À suivre"],
                projects: [],
                exampleNote: Self.example(intro: "Voici ta note d'exemple, à garder pour un compte rendu de réunion.")
            )
        case .projects:
            Plan(
                folders: ["Clients", "Idées"],
                projects: ["Mon premier projet"],
                exampleNote: Self.example(intro: "Voici ta note d'exemple, à garder pour le cahier des charges d'un projet.")
            )
        case .empty:
            Plan(folders: [], projects: [], exampleNote: nil)
        }
    }

    /// La note d'exemple, qui montre ce que l'éditeur sait faire.
    private static func example(intro: String) -> (title: String, blocks: [NoteBlock]) {
        (
            "Bienvenue dans Minglezy",
            [
                NoteBlock(kind: .paragraph, text: intro),
                NoteBlock(kind: .heading, text: "Ce que tu peux faire"),
                NoteBlock(kind: .bullet, text: "Écrire des titres, des listes et des cases à cocher."),
                NoteBlock(kind: .bullet, text: "Ajouter une photo depuis le menu en haut à droite."),
                NoteBlock(kind: .bullet, text: "Ranger la note dans un dossier ou un projet."),
                NoteBlock(kind: .checkbox, text: "Cocher cette ligne pour voir ce que ça fait"),
                NoteBlock(
                    kind: .paragraph,
                    text: "Quand tu n'en as plus besoin, supprime cette note. Tu la retrouveras dans la corbeille pendant trente jours."
                ),
            ]
        )
    }
}
