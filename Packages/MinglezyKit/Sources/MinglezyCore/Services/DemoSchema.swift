#if DEBUG
import Foundation

extension DemoData {
    /// De quoi remplir le schéma CloudKit de développement avant de le déployer en production (`-demo-schema`).
    ///
    /// En développement, CloudKit crée un type ou un champ la première fois qu'on l'enregistre. En production il ne le fait plus,
    /// et l'envoi échoue. Un champ qui n'a jamais reçu de valeur n'existe donc pas dans le schéma qu'on déploie. Cette installation
    /// écrit au moins une valeur dans chaque champ que l'app envoie : une note de plus de 200 Ko (contenu compressé, `blocksPacked`),
    /// une tâche à plusieurs rappels (`extraReminders`), une liste intelligente de tâches (le type `SmartTaskList`), et un élément
    /// de chaque sorte à la corbeille (`deletedAt`).
    ///
    /// À lancer une fois, sur un appareil connecté à iCloud avec la synchronisation allumée, puis à attendre l'envoi.
    /// Jamais chez un utilisateur (décision D47).
    public static func installSchema(into services: AppServices, now: Date = .now, calendar: Calendar = .current) async throws {
        // Dossiers : un parent épinglé et coloré, un sous-dossier, et un dossier à la corbeille.
        let parent = Space(name: tr("Schéma CloudKit", "CloudKit schema"), color: "blue", isPinned: true, now: now)
        let child = Space(name: tr("Sous-dossier", "Subfolder"), parentId: parent.id, sortOrder: 1, now: now)
        let trashedSpace = Space(name: tr("Dossier à la corbeille", "Trashed folder"), now: now)
        for space in [parent, child, trashedSpace] { try await services.spaces.save(space) }
        try await services.spaces.trash(id: trashedSpace.id, now: now)

        // Une note de plus de 200 000 octets, avec chaque genre de bloc qui n'a pas besoin de fichier.
        var big = Note(title: tr("Note de plus de 200 Ko", "Note over 200 KB"), spaceId: parent.id, isFavorite: true, now: now)
        big.setBlocks(schemaBlocks())
        try await services.notes.save(big)

        // Une note à la corbeille.
        let trashedNote = Note(title: tr("Note à la corbeille", "Trashed note"), spaceId: parent.id, now: now)
        try await services.notes.save(trashedNote)
        try await services.notes.trash(id: trashedNote.id, now: now)

        // Une note avec chaque sorte de pièce jointe (fichiers, dessin, images, lien, lieu).
        #if canImport(UIKit)
            try await installAttachments(into: services, now: now)
        #endif

        let day = calendar.startOfDay(for: now)
        func date(_ days: Int, hour: Int = 9) -> Date {
            let base = calendar.date(byAdding: .day, value: days, to: day) ?? day
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: base) ?? base
        }

        // Une tâche qui utilise chaque champ : rappels en plus, bloc de temps, liste d'éléments, lien vers la note, favori.
        var full = TaskItem(
            title: tr("Tâche complète", "Full task"),
            details: tr("Utilise chaque champ envoyé à iCloud.", "Uses every field sent to iCloud."),
            dueAt: date(3),
            reminderAt: date(3, hour: 8),
            priority: .high,
            spaceId: parent.id,
            sourceNoteId: big.id,
            isFavorite: true,
            recurrence: .weekly,
            checklist: [
                ChecklistItem(title: tr("Premier élément", "First item")),
                ChecklistItem(title: tr("Deuxième élément", "Second item"), isDone: true),
            ],
            extraReminders: [date(3, hour: 7), date(2, hour: 18)],
            startMinute: 9 * 60,
            durationMinutes: 45,
            now: now
        )
        full.sortOrder = 1
        try await services.tasks.save(full)

        // Une répétition personnalisée (D145) : toutes les deux semaines, le lundi et le jeudi.
        let custom = TaskItem(
            title: tr("Répétition personnalisée", "Custom repeat"),
            dueAt: date(1),
            priority: .medium,
            spaceId: child.id,
            recurrenceRule: RecurrenceRule(interval: 2, weekdays: [2, 5]),
            now: now
        )
        try await services.tasks.save(custom)

        // Une tâche terminée (`completedAt`) et une tâche à la corbeille.
        let done = TaskItem(title: tr("Tâche terminée", "Done task"), dueAt: date(-1), priority: .low, now: now)
        try await services.tasks.save(done)
        try await services.tasks.setDone(true, id: done.id, now: now, calendar: calendar)
        let trashedTask = TaskItem(title: tr("Tâche à la corbeille", "Trashed task"), now: now)
        try await services.tasks.save(trashedTask)
        try await services.tasks.trash(id: trashedTask.id, now: now)

        // Dossier intelligent et liste intelligente de tâches, chacun gardé et un autre supprimé (`deletedAt`).
        var noteFilter = NoteFilter()
        noteFilter.pinnedOnly = true
        try await services.smartFolders.save(SmartFolder(name: tr("Dossier intelligent", "Smart folder"), filter: noteFilter, now: now))
        let trashedFolder = SmartFolder(name: tr("Dossier intelligent supprimé", "Deleted smart folder"), filter: noteFilter, now: now)
        try await services.smartFolders.save(trashedFolder)
        try await services.smartFolders.delete(id: trashedFolder.id, now: now)

        var taskFilter = TaskFilter()
        taskFilter.hasReminder = true
        try await services.smartTaskLists.save(SmartTaskList(name: tr("Liste intelligente", "Smart list"), filter: taskFilter, now: now))
        let trashedList = SmartTaskList(name: tr("Liste intelligente supprimée", "Deleted smart list"), filter: taskFilter, now: now)
        try await services.smartTaskLists.save(trashedList)
        try await services.smartTaskLists.delete(id: trashedList.id, now: now)
    }

    /// Les blocs d'une note qui dépasse 200 000 octets une fois écrite en JSON (`CloudKitMapping.packingThreshold`).
    private static func schemaBlocks() -> [NoteBlock] {
        var blocks: [NoteBlock] = [
            NoteBlock(kind: .title, text: tr("Un exemple de chaque genre de bloc", "One of each block kind")),
            NoteBlock(kind: .heading, text: tr("Sous-titre", "Heading")),
            NoteBlock(kind: .subheading, text: tr("Titre secondaire", "Subheading")),
            NoteBlock(kind: .paragraph, text: tr("Un paragraphe.", "A paragraph.")),
            NoteBlock(kind: .bullet, text: tr("Une puce", "A bullet")),
            NoteBlock(kind: .numbered, text: tr("Un élément numéroté", "A numbered item")),
            NoteBlock(kind: .checkbox, text: tr("Une case à cocher", "A checkbox")),
            NoteBlock(kind: .checkbox, text: tr("Une case cochée", "A checked box"), isChecked: true),
            NoteBlock(kind: .quote, text: tr("Une citation", "A quote")),
            NoteBlock(kind: .monospaced, text: "let x = 42"),
            NoteBlock(kind: .link, text: "Apple", url: tr("https://www.apple.com/fr/", "https://www.apple.com/")),
            NoteBlock(kind: .place, text: tr("Tour Eiffel, Paris", "Eiffel Tower, Paris"), latitude: 48.8584, longitude: 2.2945),
            NoteBlock(kind: .graph, text: "y = x²", attachmentId: UUID()),
        ]
        var table = NoteBlock.table(rows: 3, columns: 3)
        table.cells = [["A", "B", "C"], ["1", "2", "3"], ["4", "5", "6"]]
        blocks.append(table)

        // Environ 256 000 octets de texte, pour passer le seuil de 200 000 octets.
        let words = ["minglezy", "note", "tâche", "dossier", "rappel", "idée", "lundi", "projet", "photo", "liste", "carte", "lecture"]
        for index in 0..<320 {
            var sentence = ""
            var position = index
            while sentence.utf8.count < 800 {
                sentence += words[position % words.count] + " "
                position += 5 + index % 7
            }
            blocks.append(NoteBlock(kind: .paragraph, text: sentence))
        }
        blocks.append(NoteBlock(kind: .paragraph, text: tr("Fin de la note.", "End of the note.")))
        return blocks
    }
}
#endif
