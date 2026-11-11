import CryptoKit
import Foundation
import MinglezyCore
import MinglezyEditor
import Observation

/// Une note verrouillée ouverte : son contenu lisible, telle qu'on l'édite, la version chiffrée que la base garde, et la clé.
struct UnlockedNote {
    let note: Note
    let sealed: Note
    let key: SymmetricKey

    /// Ouvre une note verrouillée avec la clé des notes. `nil` si cette clé ne l'ouvre pas.
    init?(sealed: Note, key: SymmetricKey) {
        guard let note = try? sealed.opened(with: key) else { return nil }
        self.note = note
        self.sealed = sealed
        self.key = key
    }
}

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
        didSet { if title != oldValue, !showsReceivedChange { markDirty() } }
    }

    private(set) var saveFailed = false
    /// Les tâches qui viennent de cette note, ouvertes et terminées.
    private(set) var noteTasks: [TaskItem] = []
    private(set) var isFavorite: Bool
    /// Le contenu est chiffré dans la base (décision D94). En mémoire, la note reste lisible tant qu'on l'édite.
    private(set) var isLocked: Bool
    /// L'espace où la note est rangée.
    private(set) var spaceId: UUID?

    /// Vrai pendant qu'on affiche une version reçue d'ailleurs : ce n'est pas une modification de l'utilisateur.
    @ObservationIgnored private var showsReceivedChange = false
    @ObservationIgnored private var note: Note
    @ObservationIgnored private var isPersisted: Bool
    @ObservationIgnored private var isDirty = false
    @ObservationIgnored private var isDeleted = false
    /// Vrai dès que l'utilisateur a modifié la note pendant cette ouverture. Une note seulement lue ne reçoit pas de suggestion.
    @ObservationIgnored private(set) var hasEdited = false
    /// La note telle que la base la gardait à l'ouverture ou au dernier enregistrement, pour repérer une modification venue d'ailleurs.
    @ObservationIgnored private var known: Note?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let saves = SaveQueue()
    @ObservationIgnored private let notes: NoteRepository
    /// La clé qui chiffre la note à chaque enregistrement. `nil` pour une note qui n'est pas verrouillée.
    @ObservationIgnored private var lockKey: SymmetricKey?
    /// La clé d'une note dont on vient de retirer le verrou : ses fichiers seront remis en clair au prochain enregistrement.
    @ObservationIgnored private var releasedKey: SymmetricKey?

    /// La clé qui chiffre les fichiers ajoutés à la note pendant qu'elle est verrouillée (D129). `nil` sinon.
    var attachmentKey: SymmetricKey? { lockKey }

    /// Vrai si la note contient des blocs que cette version de l'app ne sait pas lire : elle s'ouvre en lecture seule.
    let isUnreadable: Bool

    init(note: Note, notes: NoteRepository, isNew: Bool, unlocked: UnlockedNote? = nil) {
        self.note = unlocked?.note ?? note
        self.notes = notes
        self.lockKey = unlocked?.key
        self.isLocked = unlocked != nil
        self.isFavorite = note.isFavorite
        self.spaceId = note.spaceId
        self.isPersisted = !isNew
        // `known` est la note telle que la base la garde : chiffrée pour une note verrouillée.
        self.known = isNew ? nil : (unlocked?.sealed ?? note)
        self.title = self.note.title
        self.blocks = self.note.blockList
        self.isUnreadable = !NoteContent.isFullyReadable(self.note.blocks)
        controller.onChange = { [weak self] in self?.markDirty() }
    }

    var noteId: Note.ID { note.id }

    /// Une note partagée a changé ailleurs pendant qu'on l'écrit (décision D113, jalon 3). Ce que les autres ont écrit est fusionné
    /// avec ce qu'on est en train de taper, bloc par bloc, et le curseur reste où il est. Si le résultat diffère de la version reçue,
    /// il repart avec le prochain enregistrement. Sans effet pour notre propre enregistrement, vu en retour.
    func receive(_ fresh: Note) {
        guard fresh.id == note.id, !fresh.isLocked, !isLocked, !isDeleted else { return }
        if let known, fresh.updatedAt.databaseMilliseconds == known.updatedAt.databaseMilliseconds { return }
        captureContent()
        // Notre propre enregistrement, vu avant qu'on ait fini de le suivre : rien n'a changé pour l'éditeur.
        if fresh.title == note.title && fresh.blocks == note.blocks {
            known = fresh
            return
        }
        integrate(remote: fresh, base: known ?? fresh, stored: fresh)
    }

    /// Met dans l'éditeur la fusion de ce qu'on a tapé (`note`, relu de l'éditeur) avec `remote`, à partir de `base`.
    private func integrate(remote: Note, base: Note, stored: Note) {
        let merged = NoteMerge.merge(base: base.blockList, local: note.blockList, remote: remote.blockList)
        let mergedTitle = NoteMerge.mergeTitle(base: base.title, local: note.title, remote: remote.title, localIsNewer: true)
        var next = remote
        next.setBlocks(merged)
        next.title = mergedTitle
        let editorChanges = next.blocks != note.blocks
        // Pendant une saisie composée, l'éditeur ne peut rien remplacer. On garde alors ce qu'on a tapé et l'ancienne version
        // connue : le prochain enregistrement verra le changement reçu et refera la fusion, au lieu de l'effacer (D147).
        if editorChanges, !controller.reload(merged, keepingCaret: true) {
            requestSave()
            return
        }
        showsReceivedChange = true
        title = mergedTitle
        showsReceivedChange = false
        known = stored
        note = next
        isFavorite = next.isFavorite
        spaceId = next.spaceId
        // Ce qu'on a tapé et que les autres n'ont pas encore : à envoyer.
        if next.blocks != remote.blocks || next.title != remote.title { requestSave() }
    }

    /// Une note en lecture seule (partage, décision D113) a changé chez son propriétaire : on montre la nouvelle version.
    /// Ce n'est pas une modification de l'utilisateur, la note n'est pas réenregistrée. Sans effet si elle n'a pas changé.
    func showReceived(_ fresh: Note) {
        guard fresh.updatedAt != note.updatedAt, !fresh.isLocked else { return }
        showsReceivedChange = true
        title = fresh.title
        showsReceivedChange = false
        note = fresh
        known = fresh
        controller.reload(fresh.blockList)
    }

    /// Suit les tâches de la note. Les cases liées prennent l'état de leur tâche, qui fait foi (décision D58), sans que
    /// la note soit enregistrée pour autant.
    func observeTasks(_ repository: TaskRepository) async {
        do {
            for try await tasks in repository.observeTasks(ofNote: note.id) {
                noteTasks = tasks
                let states = Dictionary(tasks.map { ($0.id, $0.status == .done) }, uniquingKeysWith: { first, _ in first })
                controller.applyLinkedTasks(states)
            }
        } catch {}
    }

    func markDirty() {
        hasEdited = true
        requestSave()
    }

    /// Demande l'enregistrement dans une demi-seconde, sans que ce soit une modification de l'utilisateur.
    private func requestSave() {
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

    /// La note telle qu'elle est à l'écran, lisible même si elle est verrouillée : on ne l'ouvre qu'après le mot de passe.
    /// Sert à l'export, qui ne doit pas dépendre de ce que la base a déjà enregistré.
    func exportSnapshot() -> Note {
        captureContent()
        return note
    }

    /// Vrai si une case de la note est liée à une tâche : la note ne peut pas être verrouillée (décision D95).
    var hasLinkedTasks: Bool {
        (controller.currentBlocks() ?? note.blockList).contains { $0.taskId != nil }
    }

    /// Verrouille la note : elle est chiffrée avec `key` dès le prochain enregistrement. Sans titre, la première ligne du texte
    /// en tient lieu, car le titre est la seule chose qu'on verra de la note verrouillée. Refusé (`false`) si une case est liée
    /// à une tâche.
    @discardableResult
    func lock(with key: SymmetricKey) -> Bool {
        guard !isLocked, !hasLinkedTasks else { return false }
        captureContent()
        if note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let first = note.suggestedTitle {
            title = first
            note.title = first
        }
        lockKey = key
        isLocked = true
        markDirty()
        return true
    }

    /// Retire le verrou : la note est de nouveau enregistrée en clair, comme avant.
    func removeLock() {
        guard isLocked else { return }
        captureContent()
        releasedKey = lockKey
        lockKey = nil
        isLocked = false
        markDirty()
    }

    /// Remet le contenu d'une ancienne version de la note partagée (D129). C'est une modification comme une autre : elle part chez
    /// les autres personnes et devient à son tour une version. Ce qu'il y avait juste avant reste dans l'historique.
    func restore(_ version: NoteVersion) async {
        guard !isLocked, !controller.isReadOnly else { return }
        // Ce qui vient d'être tapé est enregistré d'abord, pour devenir la version d'avant la remise (D147).
        captureContent()
        await flush()
        let blocks = version.blockList
        title = version.title
        note.title = version.title
        note.setBlocks(blocks)
        controller.reload(blocks, keepingCaret: true)
        markDirty()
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

    /// La note telle qu'elle est maintenant, enregistrée en base. `nil` si rien n'est écrit.
    func persistedSnapshot() async -> Note? {
        captureContent()
        isDirty = true
        await flush()
        return isPersisted && !note.isBlank ? note : nil
    }

    /// Enregistre la note si elle a changé, après les enregistrements déjà demandés (voir `SaveQueue`).
    func flush() async {
        await saves.run { [weak self] in await self?.save() }
    }

    private func save() async {
        // Une note que cette version ne lit pas en entier n'est jamais réécrite : ce qui n'a pas été lu serait perdu (D147).
        guard isDirty, !isDeleted, !isUnreadable else { return }
        isDirty = false
        guard isPersisted || !note.isBlank else { return }
        note.updatedAt = .now
        let sent = note
        do {
            // Une note verrouillée ne quitte jamais la mémoire en clair : seul son contenu chiffré est écrit.
            let stored = try lockKey.map { try sent.sealed(with: $0) } ?? sent
            // Si la synchronisation a modifié la note pendant l'édition, rien n'est écrasé : on continue dans une copie.
            let saved = try await notes.saveEdited(stored, basedOn: known)
            let shown = try lockKey.map { try saved.opened(with: $0) } ?? saved
            known = saved
            isPersisted = true
            saveFailed = false
            await protectAttachments(of: saved)
            if saved.id == sent.id, lockKey == nil, shown.blocks != sent.blocks || shown.title != sent.title {
                // Des changements d'autres personnes ont été fusionnés à l'enregistrement : l'éditeur les montre, avec la frappe d'entre-temps.
                captureContent()
                integrate(remote: shown, base: sent, stored: saved)
            } else {
                adopt(shown, sent: sent)
            }
        } catch is SharedStructureError {
            // Le dossier choisi refuse la note (dossier reçu d'une autre personne) : elle reste où elle était, et le texte est
            // enregistré au prochain essai au lieu d'échouer à chaque fois (D147).
            spaceId = known?.spaceId
            note.spaceId = known?.spaceId
            isDirty = true
            saveFailed = true
        } catch {
            isDirty = true
            saveFailed = true
        }
    }

    /// Après l'enregistrement d'une note verrouillée, ses fichiers encore en clair sont chiffrés et le texte lu dans ses images est
    /// effacé (D129). Après le retrait du verrou, ils sont remis en clair. La note enregistrée fait foi : une copie en conflit garde
    /// ses fichiers à elle.
    private func protectAttachments(of saved: Note) async {
        if let lockKey, saved.isLocked {
            _ = try? await notes.protectAttachments(ofNote: saved.id, with: lockKey)
        } else if let key = releasedKey, !saved.isLocked {
            if (try? await notes.releaseAttachments(ofNote: saved.id, key: key)) != nil { releasedKey = nil }
        }
    }

    /// Suit la note telle que la base l'a gardée, sans perdre ce qui a été saisi pendant l'écriture : ce texte-là
    /// repart au prochain enregistrement.
    private func adopt(_ saved: Note, sent: Note) {
        var next = saved
        if note.title != sent.title { next.title = note.title }
        if note.blocks != sent.blocks {
            next.blocks = note.blocks
            next.plainText = note.plainText
        }
        if note.isFavorite != sent.isFavorite { next.isFavorite = note.isFavorite }
        if note.spaceId != sent.spaceId { next.spaceId = note.spaceId }
        if next.title != saved.title || next.blocks != saved.blocks || next.isFavorite != saved.isFavorite
            || next.spaceId != saved.spaceId
        {
            isDirty = true
        }
        note = next
        // Un favori ou un rangement fait sur un autre appareil pendant l'édition s'affiche aussitôt.
        isFavorite = next.isFavorite
        spaceId = next.spaceId
        // La frappe continue dans une copie en conflit. Le champ du titre le montre, sinon le prochain
        // enregistrement remettrait l'ancien titre à la copie et rien ne la distinguerait plus de l'original.
        if saved.id != sent.id, title == sent.title {
            title = saved.title
        }
    }

    /// À la sortie de l'écran : enregistre, et met à la corbeille une note restée vide.
    func finish() async {
        saveTask?.cancel()
        await flush()
        if isPersisted, !isDeleted, !isUnreadable, note.isBlank {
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
        // Un enregistrement en cours se termine d'abord : la note qu'il vient de créer part aussi à la corbeille.
        await saves.drain()
        if isPersisted {
            try? await notes.trash(id: note.id)
        }
    }

    /// Crée une copie de la note, avec son contenu tel qu'il est maintenant. `nil` si la note est encore vide.
    func duplicate() async -> Note? {
        guard let snapshot = await persistedSnapshot() else { return nil }
        return try? await notes.duplicate(id: snapshot.id)
    }

    func addImage(_ data: Data) async -> UUID? {
        try? await notes.addImage(data, noteId: note.id, sealedWith: lockKey)
    }
}

extension NoteEditorModel {
    /// Range un fichier dans les pièces jointes de la note. `nil` si le fichier n'a pas pu être lu.
    func addAttachment(fileAt url: URL, name: String?, move: Bool) async -> ImportedAttachment? {
        try? await notes.addAttachment(fileAt: url, name: name, noteId: noteId, move: move, sealedWith: attachmentKey)
    }
}
