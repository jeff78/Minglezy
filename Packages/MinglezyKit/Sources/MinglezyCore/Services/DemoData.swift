import Foundation

/// Des données d'exemple pour les captures d'écran de la fiche App Store et les démonstrations.
/// Elles ne sont installées que par l'argument de lancement `-demo-data`, jamais chez un utilisateur.
public enum DemoData {
    public static func install(into services: AppServices, now: Date = .now, calendar: Calendar = .current) async throws {
        let day = calendar.startOfDay(for: now)
        func offset(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: day) ?? day }
        func at(_ hour: Int, days: Int) -> Date {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: offset(days)) ?? now
        }

        let home = Space(kind: .folder, name: "Maison", now: now)
        let work = Space(kind: .folder, name: "Travail", now: now)
        let trip = Space(kind: .project, name: "Voyage à Lisbonne", now: now)
        let thesis = Space(kind: .project, name: "Mémoire de master", now: now)
        for space in [home, work, trip, thesis] { try await services.spaces.save(space) }

        func note(_ title: String, _ blocks: [NoteBlock], space: Space? = nil, favorite: Bool = false, minutesAgo: Int) -> Note {
            var note = Note(title: title, spaceId: space?.id, isFavorite: favorite, now: now.addingTimeInterval(Double(-minutesAgo) * 60))
            note.setBlocks(blocks)
            return note
        }

        let notes = [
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
                ],
                space: work,
                minutesAgo: 90
            ),
            note(
                "Itinéraire Lisbonne",
                [
                    NoteBlock(kind: .heading, text: "Jour 1"),
                    NoteBlock(kind: .bullet, text: "Arrivée en fin de matinée, dépôt des valises"),
                    NoteBlock(kind: .bullet, text: "Balade dans l'Alfama et dîner à Bairro Alto"),
                    NoteBlock(kind: .heading, text: "Jour 2"),
                    NoteBlock(kind: .bullet, text: "Belém et ses pastéis, puis la tour"),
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
                ],
                space: home,
                minutesAgo: 2_900
            ),
        ]
        for note in notes { try await services.notes.save(note) }

        let tasks = [
            TaskItem(title: "Rendre le chapitre 2 à ma directrice", dueAt: offset(-1), priority: .high, spaceId: thesis.id, now: now),
            TaskItem(title: "Appeler le dentiste", dueAt: offset(0), reminderAt: at(17, days: 0), priority: .medium, now: now),
            TaskItem(title: "Envoyer le planning mis à jour", dueAt: offset(0), priority: .high, spaceId: work.id, now: now),
            TaskItem(title: "Réserver les billets de train", dueAt: offset(3), priority: .medium, spaceId: trip.id, now: now),
            TaskItem(title: "Renouveler l'assurance habitation", dueAt: offset(9), spaceId: home.id, now: now),
            TaskItem(title: "Ranger le bureau", priority: .low, now: now),
        ]
        for task in tasks { try await services.tasks.save(task) }
        var done = TaskItem(title: "Imprimer les cartes d'embarquement", dueAt: offset(-2), spaceId: trip.id, now: now)
        done.status = .done
        done.completedAt = now.addingTimeInterval(-3_600)
        try await services.tasks.save(done)
    }
}
