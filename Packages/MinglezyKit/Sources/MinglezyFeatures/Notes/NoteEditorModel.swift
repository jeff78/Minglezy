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

    @ObservationIgnored private var note: Note
    @ObservationIgnored private var isPersisted: Bool
    @ObservationIgnored private var isDirty = false
    @ObservationIgnored private var isDeleted = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let notes: NoteRepository

    init(note: Note, notes: NoteRepository, isNew: Bool) {
        self.note = note
        self.notes = notes
        self.isPersisted = !isNew
        self.title = note.title
        self.blocks = note.blockList
        controller.onChange = { [weak self] in self?.markDirty() }
    }

    var noteId: Note.ID { note.id }

    func markDirty() {
        isDirty = true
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
            try await notes.save(note)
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
