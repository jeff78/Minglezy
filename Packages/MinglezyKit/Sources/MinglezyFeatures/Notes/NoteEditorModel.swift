import Foundation
import MinglezyCore
import MinglezyEditor
import Observation

/// État d'une note en cours d'édition, avec sauvegarde automatique.
///
/// Rien n'est écrit en base tant que la note est vide. Les modifications sont
/// enregistrées 0,5 s après la dernière frappe, quand l'app passe en arrière-plan
/// et quand l'utilisateur quitte l'écran.
@MainActor
@Observable
final class NoteEditorModel {
    let controller = EditorController()
    let blocks: [NoteBlock]
    var title: String {
        didSet { if title != oldValue { markDirty() } }
    }

    private(set) var saveFailed = false
    private(set) var isFavorite: Bool
    /// L'espace où la note est rangée.
    private(set) var spaceId: UUID?

    @ObservationIgnored private var note: Note
    @ObservationIgnored private var isPersisted: Bool
    @ObservationIgnored private var isDirty = false
    @ObservationIgnored private var isDeleted = false
    /// Vrai dès que l'utilisateur a modifié la note pendant cette ouverture. Une note seulement lue ne reçoit pas de suggestion.
    @ObservationIgnored private(set) var hasEdited = false
    /// La note telle que la base la gardait à l'ouverture ou au dernier enregistrement, pour repérer une modification venue d'ailleurs.
    @ObservationIgnored private var known: Note?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let notes: NoteRepository
    @ObservationIgnored private let spaces: SpaceRepository

    init(note: Note, notes: NoteRepository, spaces: SpaceRepository, isNew: Bool) {
        self.note = note
        self.notes = notes
        self.spaces = spaces
        self.isFavorite = note.isFavorite
        self.spaceId = note.spaceId
        self.isPersisted = !isNew
        self.known = isNew ? nil : note
        self.title = note.title
        self.blocks = note.blockList
        controller.onChange = { [weak self] in self?.markDirty() }
    }

    var noteId: Note.ID { note.id }

    func markDirty() {
        isDirty = true
        hasEdited = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.captureContent()
            await self?.flush()
        }
    }

    /// Copie le contenu de l'éditeur dans la note. À appeler tant que l'éditeur est à l'écran.
    func captureContent() {
        note.title = title
        if let current = controller.currentBlocks() {
            note.setBlocks(current)
        }
    }

    func setFavorite(_ value: Bool) {
        guard value != isFavorite else { return }
        isFavorite = value
        note.isFavorite = value
        markDirty()
    }

    func setSpace(_ id: UUID?) {
        guard id != spaceId else { return }
        spaceId = id
        note.spaceId = id
        markDirty()
    }

    /// Transforme la note en projet qui la contient. Renvoie le projet, ou `nil` si la note est vide.
    func makeProject() async -> Space? {
        guard await persistedSnapshot() != nil,
            let project = try? await spaces.makeProject(fromNote: note.id)
        else { return nil }
        // Le projet est déjà écrit en base : on suit sans remettre la note en attente d'enregistrement.
        note.spaceId = project.id
        spaceId = project.id
        return project
    }

    /// La note telle qu'elle est maintenant, enregistrée en base. `nil` si rien n'est écrit.
    func persistedSnapshot() async -> Note? {
        captureContent()
        isDirty = true
        await flush()
        return isPersisted && !note.isBlank ? note : nil
    }

    func flush() async {
        guard isDirty, !isDeleted else { return }
        isDirty = false
        guard isPersisted || !note.isBlank else { return }
        note.updatedAt = .now
        do {
            // Si la synchronisation a modifié la note pendant l'édition, rien n'est écrasé : on continue dans une copie.
            note = try await notes.saveEdited(note, basedOn: known)
            known = note
            isPersisted = true
            saveFailed = false
        } catch {
            isDirty = true
            saveFailed = true
        }
    }

    /// À la sortie de l'écran : enregistre, et met à la corbeille une note restée vide.
    func finish() async {
        saveTask?.cancel()
        await flush()
        if isPersisted, !isDeleted, note.isBlank {
            try? await notes.trash(id: note.id)
        }
    }

    /// La suggestion à proposer à la sortie, seulement si la note a été modifiée et existe toujours.
    func suggestion(using service: SuggestionService) async -> Suggestion? {
        guard hasEdited, isPersisted, !isDeleted, !note.isBlank else { return nil }
        return await service.suggestion(forNote: note.id)
    }

    func delete() async {
        saveTask?.cancel()
        isDeleted = true
        if isPersisted {
            try? await notes.trash(id: note.id)
        }
    }

    func addImage(_ data: Data) async -> UUID? {
        try? await notes.addImage(data, noteId: note.id)
    }
}
