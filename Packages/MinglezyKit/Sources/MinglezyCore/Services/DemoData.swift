#if DEBUG
import Foundation

/// Des données d'exemple pour les captures d'écran de la fiche App Store et les démonstrations.
/// Elles ne sont installées que par l'argument de lancement `-demo-data`, jamais chez un utilisateur.
public enum DemoData {
    private struct Spaces {
        let home: Space
        let work: Space
        let trip: Space
        let thesis: Space

        init(now: Date) {
            home = Space(name: "Maison", now: now)
            work = Space(name: "Travail", now: now)
            trip = Space(name: "Voyage à Lisbonne", now: now)
            thesis = Space(name: "Mémoire de master", now: now)
        }

        var all: [Space] { [home, work, trip, thesis] }
    }

    /// Les dates relatives à aujourd'hui.
    private struct Days {
        let now: Date
        let calendar: Calendar

        func offset(_ days: Int) -> Date {
            let day = calendar.startOfDay(for: now)
            return calendar.date(byAdding: .day, value: days, to: day) ?? day
        }

        func at(_ hour: Int, days: Int) -> Date {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: offset(days)) ?? now
        }
    }

    public static func install(into services: AppServices, now: Date = .now, calendar: Calendar = .current) async throws {
        let spaces = Spaces(now: now)
        for space in spaces.all { try await services.spaces.save(space) }
        for note in notes(in: spaces, now: now) { try await services.notes.save(note) }
        for task in tasks(in: spaces, days: Days(now: now, calendar: calendar), now: now) { try await services.tasks.save(task) }
    }

    /// Beaucoup de dossiers qui ont des tâches ouvertes, pour essayer les puces de filtre quand elles débordent (`-many-folders`).
    /// Vingt-trois « Projet nn » (de une à cinq tâches chacun) et « Jardin », avec une seule tâche.
    public static func installManyFolders(into services: AppServices, now: Date = .now) async throws {
        let names = (1...23).map { "Projet " + ($0 < 10 ? "0" : "") + String($0) } + ["Jardin"]
        for (index, name) in names.enumerated() {
            let space = Space(name: name, sortOrder: Double(index), now: now)
            try await services.spaces.save(space)
            let count = name == "Jardin" ? 1 : index % 5 + 1
            for number in 1...count {
                try await services.tasks.save(TaskItem(title: "\(name), tâche \(number)", spaceId: space.id, now: now))
            }
        }
    }

    /// Une cinquantaine d'étiquettes, pour essayer la liste complète quand il y en a beaucoup (`-many-tags`) : « #étiquette01 »
    /// à « #étiquette50 », la première dans cinquante notes et la dernière dans une seule.
    public static func installManyTags(into services: AppServices, now: Date = .now) async throws {
        for number in 1...50 {
            var note = Note(title: "Note étiquetée \(number)", now: now.addingTimeInterval(Double(-number) * 60))
            let tags = (1...number).map { "#étiquette" + ($0 < 10 ? "0" : "") + String($0) }
            note.setBlocks([NoteBlock(text: tags.joined(separator: " "))])
            try await services.notes.save(note)
        }
    }

    private static func notes(in spaces: Spaces, now: Date) -> [Note] {
        weekendAndWorkNotes(in: spaces, now: now) + tripAndStudyNotes(in: spaces, now: now)
    }

    private static func weekendAndWorkNotes(in spaces: Spaces, now: Date) -> [Note] {
        let work = spaces.work
        func note(_ title: String, _ blocks: [NoteBlock], space: Space? = nil, favorite: Bool = false, minutesAgo: Int) -> Note {
            var note = Note(title: title, spaceId: space?.id, isFavorite: favorite, now: now.addingTimeInterval(Double(-minutesAgo) * 60))
            note.setBlocks(blocks)
            return note
        }

        return [
            note(
                "Idées pour le week-end",
                [
                    NoteBlock(text: "Quelques envies pour samedi et dimanche."),
                    NoteBlock(kind: .heading, text: "Sorties"),
                    NoteBlock(kind: .bullet, text: "Marché de producteurs au bord du canal"),
                    NoteBlock(kind: .bullet, text: "Exposition de photos au musée"),
                    NoteBlock(kind: .bullet, text: "Pique-nique si le temps le permet"),
                    NoteBlock(kind: .heading, text: "À préparer"),
                    NoteBlock(kind: .checkbox, text: "Réserver une table pour dimanche midi"),
                    NoteBlock(kind: .checkbox, text: "Recharger la batterie de l'appareil photo", isChecked: true),
                    NoteBlock(kind: .checkbox, text: "Préparer le pique-nique"),
                    NoteBlock(kind: .heading, text: "Si on a le temps"),
                    NoteBlock(kind: .bullet, text: "Passer à la librairie du coin"),
                    NoteBlock(kind: .bullet, text: "Appeler les cousins pour dimanche soir"),
                    NoteBlock(text: "#weekend #idées"),
                ],
                favorite: true,
                minutesAgo: 5
            ),
            note(
                "Compte rendu de la réunion produit",
                [
                    NoteBlock(text: "Présents : toute l'équipe, en visio."),
                    NoteBlock(kind: .heading, text: "Décisions"),
                    NoteBlock(kind: .bullet, text: "Sortie de la version 2 repoussée d'une semaine"),
                    NoteBlock(kind: .bullet, text: "Priorité à la recherche et aux rappels"),
                    NoteBlock(kind: .checkbox, text: "Envoyer le planning mis à jour"),
                    NoteBlock(text: "#travail"),
                ],
                space: work,
                minutesAgo: 90
            ),
        ]
    }

    private static func tripAndStudyNotes(in spaces: Spaces, now: Date) -> [Note] {
        let home = spaces.home
        let trip = spaces.trip
        let thesis = spaces.thesis
        func note(_ title: String, _ blocks: [NoteBlock], space: Space? = nil, favorite: Bool = false, minutesAgo: Int) -> Note {
            var note = Note(title: title, spaceId: space?.id, isFavorite: favorite, now: now.addingTimeInterval(Double(-minutesAgo) * 60))
            note.setBlocks(blocks)
            return note
        }

        return [
            note(
                "Itinéraire Lisbonne",
                [
                    NoteBlock(kind: .heading, text: "Jour 1"),
                    NoteBlock(kind: .bullet, text: "Arrivée en fin de matinée, dépôt des valises"),
                    NoteBlock(kind: .bullet, text: "Balade dans l'Alfama et dîner à Bairro Alto"),
                    NoteBlock(kind: .heading, text: "Jour 2"),
                    NoteBlock(kind: .bullet, text: "Belém et ses pastéis, puis la tour"),
                    NoteBlock(text: "#voyage"),
                ],
                space: trip,
                favorite: true,
                minutesAgo: 300
            ),
            note(
                "Plan du chapitre 3",
                [
                    NoteBlock(text: "Reprendre la partie méthode avant de rédiger les résultats."),
                    NoteBlock(kind: .checkbox, text: "Relire les trois articles de référence"),
                    NoteBlock(kind: .checkbox, text: "Refaire le schéma de l'expérience"),
                ],
                space: thesis,
                minutesAgo: 1_500
            ),
            note(
                "Liste de courses",
                [
                    NoteBlock(kind: .checkbox, text: "Pain complet"),
                    NoteBlock(kind: .checkbox, text: "Citrons et basilic"),
                    NoteBlock(kind: .checkbox, text: "Café en grains"),
                    NoteBlock(text: "#maison"),
                ],
                space: home,
                minutesAgo: 2_900
            ),
        ]
    }

    private static func tasks(in spaces: Spaces, days: Days, now: Date) -> [TaskItem] {
        let home = spaces.home
        let work = spaces.work
        let trip = spaces.trip
        let thesis = spaces.thesis
        func offset(_ count: Int) -> Date { days.offset(count) }
        func at(_ hour: Int, days count: Int) -> Date { days.at(hour, days: count) }
        var done = TaskItem(title: "Imprimer les cartes d'embarquement", dueAt: offset(-2), spaceId: trip.id, now: now)
        done.status = .done
        done.completedAt = now.addingTimeInterval(-3_600)

        return [
            TaskItem(title: "Rendre le chapitre 2 à ma directrice", dueAt: offset(-1), priority: .high, spaceId: thesis.id, now: now),
            TaskItem(title: "Appeler le dentiste", dueAt: offset(0), reminderAt: at(17, days: 0), priority: .medium, now: now),
            TaskItem(title: "Envoyer le planning mis à jour", dueAt: offset(0), priority: .high, spaceId: work.id, now: now),
            TaskItem(title: "Réserver les billets de train", dueAt: offset(3), priority: .medium, spaceId: trip.id, now: now),
            TaskItem(title: "Renouveler l'assurance habitation", dueAt: offset(9), spaceId: home.id, now: now),
            TaskItem(title: "Ranger le bureau", priority: .low, now: now),
            done,
        ]
    }
}
#endif
