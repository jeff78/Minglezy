#if DEBUG
import Foundation

/// Des données d'exemple pour les captures d'écran de la fiche App Store et les démonstrations.
/// Elles ne sont installées que par l'argument de lancement `-demo-data`, jamais chez un utilisateur.
public enum DemoData {
    /// Les textes d'exemple en anglais américain (`-demo-english`), pour les captures de la fiche App Store en anglais.
    static let isEnglish = ProcessInfo.processInfo.arguments.contains("-demo-english")

    static func tr(_ french: String, _ english: String) -> String { isEnglish ? english : french }

    private struct Spaces {
        let home: Space
        let work: Space
        let trip: Space
        let thesis: Space

        init(now: Date) {
            home = Space(name: tr("Maison", "Home"), now: now)
            work = Space(name: tr("Travail", "Work"), now: now)
            trip = Space(name: tr("Voyage à Lisbonne", "Lisbon trip"), now: now)
            thesis = Space(name: tr("Mémoire de master", "Master's thesis"), now: now)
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
        for var note in notes(in: spaces, now: now) {
            if hasPhotos, let photo = photos[note.title] { note = try await adding(photo: photo, to: note, services: services) }
            try await services.notes.save(note)
        }
        if hasPhotos {
            for var note in photoNotes(in: spaces, now: now) {
                if let photo = photos[note.title] { note = try await adding(photo: photo, to: note, services: services) }
                try await services.notes.save(note)
            }
        }
        for task in tasks(in: spaces, days: Days(now: now, calendar: calendar), now: now) { try await services.tasks.save(task) }
        if hasPhotos {
            // Un dossier de voyage mieux rempli, pour sa capture.
            let days = Days(now: now, calendar: calendar)
            let trip = spaces.trip
            for task in [
                TaskItem(title: tr("Prendre la carte Lisboa Card", "Get the Lisboa Card"), dueAt: days.offset(5), priority: .medium, spaceId: trip.id, now: now),
                TaskItem(title: tr("Télécharger les cartes hors ligne", "Download offline maps"), dueAt: days.offset(6), spaceId: trip.id, now: now),
            ] { try await services.tasks.save(task) }
            for note in tripNotes(in: spaces, now: now) { try await services.notes.save(note) }
        }
    }

    // MARK: - Photos (`-demo-photos`)

    /// Des photos libres de droit dans les notes d'exemple, pour les captures de la fiche App Store (`-demo-photos`, D164).
    /// Elles sont dans `Minglezy/DemoImages` (CC0, sources dans `docs/appstore/IMAGE-CREDITS.md`) et ne vont pas dans l'app publiée.
    static let hasPhotos = ProcessInfo.processInfo.arguments.contains("-demo-photos")
    /// `-demo-no-video` : la note de pièces jointes n'a pas sa vidéo, dont la vignette est un aplat bleu peu flatteur (vidéos d'aperçu, D166).
    static let hasNoVideo = ProcessInfo.processInfo.arguments.contains("-demo-no-video")

    /// Le titre de chaque note qui porte une photo, et le nom du fichier.
    static var photos: [String: String] {
        [
            tr("Idées pour le week-end", "Weekend ideas"): "sunset-picnic",
            tr("Compte rendu de la réunion produit", "Product meeting notes"): "coffee-friends",
            tr("Itinéraire Lisbonne", "Lisbon itinerary"): "lisbon-tram",
            tr("Plan du chapitre 3", "Chapter 3 plan"): "desk-books",
            tr("Liste de courses", "Shopping list"): "lemon-herbs",
            tr("Randonnée du dimanche", "Sunday hike"): "mountain-hike",
            tr("Cake au citron", "Lemon loaf"): "lemon-loaf",
            tr("Marché du samedi", "Saturday market"): "market-tomatoes",
        ]
    }

    /// La note, avec la photo juste après son premier paragraphe. Sans le fichier (tests du package, sans l'app), elle reste telle quelle.
    private static func adding(photo: String, to note: Note, services: AppServices) async throws -> Note {
        guard let url = Bundle.main.url(forResource: "demo-" + photo, withExtension: "jpg"),
            let data = try? Data(contentsOf: url),
            let imageId = try await services.notes.addImage(data, noteId: note.id)
        else { return note }
        var note = note
        var blocks = note.blockList
        blocks.insert(NoteBlock(kind: .image, attachmentId: imageId), at: min(1, blocks.count))
        note.setBlocks(blocks)
        return note
    }

    /// Deux notes de plus dans le dossier du voyage.
    private static func tripNotes(in spaces: Spaces, now: Date) -> [Note] {
        func note(_ title: String, _ blocks: [NoteBlock], minutesAgo: Int) -> Note {
            var note = Note(title: title, spaceId: spaces.trip.id, now: now.addingTimeInterval(Double(-minutesAgo) * 60))
            note.setBlocks(blocks)
            return note
        }
        return [
            note(
                tr("Restaurants à essayer", "Restaurants to try"),
                [
                    NoteBlock(kind: .bullet, text: tr("Une tasca près du marché de Campo de Ourique", "A tasca near the Campo de Ourique market")),
                    NoteBlock(kind: .bullet, text: tr("Les pastéis de Belém, tôt le matin", "The pastéis de Belém, early in the morning")),
                ],
                minutesAgo: 6_000
            ),
            note(
                tr("Valise", "Packing list"),
                [
                    NoteBlock(kind: .checkbox, text: tr("Chaussures confortables", "Comfortable shoes")),
                    NoteBlock(kind: .checkbox, text: tr("Adaptateur de prise", "Plug adapter")),
                    NoteBlock(kind: .checkbox, text: tr("Crème solaire", "Sunscreen")),
                ],
                minutesAgo: 6_500
            ),
        ]
    }

    /// Trois notes de plus, pour que la galerie ait de quoi remplir l'écran.
    private static func photoNotes(in spaces: Spaces, now: Date) -> [Note] {
        func note(_ title: String, _ blocks: [NoteBlock], minutesAgo: Int) -> Note {
            var note = Note(title: title, now: now.addingTimeInterval(Double(-minutesAgo) * 60))
            note.setBlocks(blocks)
            return note
        }
        return [
            note(
                tr("Randonnée du dimanche", "Sunday hike"),
                [
                    NoteBlock(text: tr("Sentier du lac, trois heures aller-retour.", "Lake trail, three hours round trip.")),
                    NoteBlock(kind: .checkbox, text: tr("De l'eau et des fruits secs", "Water and trail mix")),
                    NoteBlock(kind: .checkbox, text: tr("Une couche chaude", "A warm layer")),
                    NoteBlock(text: tr("#sortie", "#outdoors")),
                ],
                minutesAgo: 40
            ),
            note(
                tr("Cake au citron", "Lemon loaf"),
                [
                    NoteBlock(text: tr("La recette de ma grand-mère, à refaire.", "Grandma's recipe, to make again.")),
                    NoteBlock(kind: .bullet, text: tr("Trois citrons et un peu de lavande", "Three lemons and a little lavender")),
                    NoteBlock(kind: .bullet, text: tr("Glaçage au sucre glace", "Powdered sugar glaze")),
                    NoteBlock(text: tr("#recette", "#recipe")),
                ],
                minutesAgo: 600
            ),
            note(
                tr("Marché du samedi", "Saturday market"),
                [
                    NoteBlock(text: tr("Les tomates du stand du fond étaient les meilleures.", "The tomatoes at the back stand were the best.")),
                    NoteBlock(kind: .bullet, text: tr("Tomates, courgettes, basilic", "Tomatoes, zucchini, basil")),
                    NoteBlock(kind: .bullet, text: tr("Du miel pour les cousins", "Honey for the cousins")),
                    NoteBlock(text: tr("#marché", "#market")),
                ],
                minutesAgo: 4_000
            ),
        ]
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
                tr("Idées pour le week-end", "Weekend ideas"),
                [
                    NoteBlock(text: tr("Quelques envies pour samedi et dimanche.", "A few ideas for Saturday and Sunday.")),
                    NoteBlock(kind: .heading, text: tr("Sorties", "Outings")),
                    NoteBlock(kind: .bullet, text: tr("Marché de producteurs au bord du canal", "Farmers market by the canal")),
                    NoteBlock(kind: .bullet, text: tr("Exposition de photos au musée", "Photo exhibition at the museum")),
                    NoteBlock(kind: .bullet, text: tr("Pique-nique si le temps le permet", "Picnic if the weather allows")),
                    NoteBlock(kind: .heading, text: tr("À préparer", "To prepare")),
                    NoteBlock(kind: .checkbox, text: tr("Réserver une table pour dimanche midi", "Book a table for Sunday lunch")),
                    NoteBlock(kind: .checkbox, text: tr("Recharger la batterie de l'appareil photo", "Charge the camera battery"), isChecked: true),
                    NoteBlock(kind: .checkbox, text: tr("Préparer le pique-nique", "Pack the picnic")),
                    NoteBlock(kind: .heading, text: tr("Si on a le temps", "If we have time")),
                    NoteBlock(kind: .bullet, text: tr("Passer à la librairie du coin", "Stop by the corner bookstore")),
                    NoteBlock(kind: .bullet, text: tr("Appeler les cousins pour dimanche soir", "Call the cousins about Sunday night")),
                    NoteBlock(text: tr("#weekend #idées", "#weekend #ideas")),
                ],
                favorite: true,
                minutesAgo: 5
            ),
            note(
                tr("Compte rendu de la réunion produit", "Product meeting notes"),
                [
                    NoteBlock(text: tr("Présents : toute l'équipe, en visio.", "Attendees: the whole team, on video.")),
                    NoteBlock(kind: .heading, text: tr("Décisions", "Decisions")),
                    NoteBlock(kind: .bullet, text: tr("Sortie de la version 2 repoussée d'une semaine", "Version 2 release pushed back a week")),
                    NoteBlock(kind: .bullet, text: tr("Priorité à la recherche et aux rappels", "Priority on search and reminders")),
                    NoteBlock(kind: .checkbox, text: tr("Envoyer le planning mis à jour", "Send the revised plan to the team")),
                    NoteBlock(text: tr("#travail", "#work")),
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
                tr("Itinéraire Lisbonne", "Lisbon itinerary"),
                [
                    NoteBlock(kind: .heading, text: tr("Jour 1", "Day 1")),
                    NoteBlock(kind: .bullet, text: tr("Arrivée en fin de matinée, dépôt des valises", "Arrive late morning, drop off the bags")),
                    NoteBlock(kind: .bullet, text: tr("Balade dans l'Alfama et dîner à Bairro Alto", "Stroll through Alfama and dinner in Bairro Alto")),
                    NoteBlock(kind: .heading, text: tr("Jour 2", "Day 2")),
                    NoteBlock(kind: .bullet, text: tr("Belém et ses pastéis, puis la tour", "Belém and its pastéis, then the tower")),
                    NoteBlock(text: tr("#voyage", "#trip")),
                ],
                space: trip,
                favorite: true,
                minutesAgo: 300
            ),
            note(
                tr("Plan du chapitre 3", "Chapter 3 plan"),
                [
                    NoteBlock(text: tr("Reprendre la partie méthode avant de rédiger les résultats.", "Rework the methods section before writing up the results.")),
                    NoteBlock(kind: .checkbox, text: tr("Relire les trois articles de référence", "Reread the three reference papers")),
                    NoteBlock(kind: .checkbox, text: tr("Refaire le schéma de l'expérience", "Redo the experiment diagram")),
                ],
                space: thesis,
                minutesAgo: 1_500
            ),
            note(
                tr("Liste de courses", "Shopping list"),
                [
                    NoteBlock(kind: .checkbox, text: tr("Pain complet", "Whole wheat bread")),
                    NoteBlock(kind: .checkbox, text: tr("Citrons et basilic", "Lemons and basil")),
                    NoteBlock(kind: .checkbox, text: tr("Café en grains", "Coffee beans")),
                    NoteBlock(text: tr("#maison", "#home")),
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
        var done = TaskItem(title: tr("Imprimer les cartes d'embarquement", "Print the boarding passes"), dueAt: offset(-2), spaceId: trip.id, now: now)
        done.status = .done
        done.completedAt = now.addingTimeInterval(-3_600)

        return [
            TaskItem(title: tr("Rendre le chapitre 2 à ma directrice", "Send chapter 2 to my advisor"), dueAt: offset(-1), priority: .high, spaceId: thesis.id, now: now),
            TaskItem(title: tr("Appeler le dentiste", "Call the dentist"), dueAt: offset(0), reminderAt: at(17, days: 0), priority: .medium, now: now),
            TaskItem(title: tr("Envoyer le planning mis à jour", "Send the revised plan to the team"), dueAt: offset(0), priority: .high, spaceId: work.id, now: now),
            TaskItem(title: tr("Réserver les billets de train", "Book the train tickets"), dueAt: offset(3), priority: .medium, spaceId: trip.id, now: now),
            TaskItem(title: tr("Renouveler l'assurance habitation", "Renew home insurance"), dueAt: offset(9), spaceId: home.id, now: now),
            TaskItem(title: tr("Ranger le bureau", "Tidy the desk"), priority: .low, now: now),
            done,
        ]
    }
}
#endif
