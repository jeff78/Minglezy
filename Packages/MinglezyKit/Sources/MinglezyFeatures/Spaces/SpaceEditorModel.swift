import Foundation
import MinglezyCore
import Observation

/// État d'un dossier en cours d'édition, avec enregistrement automatique.
///
/// Comme pour les tâches, rien n'est écrit tant que le nom est vide. Effacer le nom d'un espace
/// existant garde l'ancien nom, car un espace sans nom serait introuvable.
@MainActor
@Observable
final class SpaceEditorModel {
    var name: String { didSet { if name != oldValue { markDirty() } } }
    var parentId: UUID? { didSet { if parentId != oldValue { markDirty() } } }
    /// Les espaces actuels, pour proposer les dossiers où ranger celui-ci.
    var overview = SpaceOverview()

    @ObservationIgnored private var space: Space
    @ObservationIgnored private var isPersisted: Bool
    @ObservationIgnored private var isDirty = false
    @ObservationIgnored private var isDeleted = false
    /// Vrai pour un dossier neuf tant qu'on n'a pas touché « Créer » : rien n'est écrit, et « Annuler » ne laisse aucune
    /// trace (D131).
    @ObservationIgnored private var defersSaving: Bool
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let saves = SaveQueue()
    @ObservationIgnored private let services: AppServices

    init(space: Space, services: AppServices, isNew: Bool) {
        self.space = space
        self.services = services
        self.isPersisted = !isNew
        self.defersSaving = isNew
        self.name = space.name
        self.parentId = space.parentId
    }

    var canDelete: Bool { isPersisted }

    /// Vrai quand un dossier neuf a un nom.
    var canCreate: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// « Créer » : le dossier neuf est enregistré.
    func create() async {
        defersSaving = false
        await finish()
    }

    /// Les dossiers où cet espace peut être rangé. Un dossier qui en contient déjà ne peut pas descendre d'un niveau.
    var parentChoices: [Space] { overview.tree.parentChoices(for: space) }

    func update(_ overview: SpaceOverview) {
        self.overview = overview
        // Si le dossier d'origine est à la corbeille, l'espace est montré à la racine, mais son parent n'est pas effacé :
        // il revient dedans quand le parent est restauré (D20, D147).
    }

    func markDirty() {
        isDirty = true
        guard !defersSaving else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await self?.flush()
        }
    }

    /// Enregistre l'espace s'il a changé, après les enregistrements déjà demandés (voir `SaveQueue`).
    func flush() async {
        await saves.run { [weak self] in await self?.save() }
    }

    private func save() async {
        guard isDirty, !isDeleted, !defersSaving else { return }
        isDirty = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        space.name = trimmed
        space.parentId = parentId
        space.updatedAt = .now
        do {
            try await services.spaces.save(space)
            isPersisted = true
        } catch {
            isDirty = true
        }
    }

    func finish() async {
        saveTask?.cancel()
        await flush()
    }

    func delete() async {
        saveTask?.cancel()
        isDeleted = true
        // Un enregistrement en cours se termine d'abord : l'espace qu'il vient de créer part aussi à la corbeille.
        await saves.drain()
        if isPersisted {
            await services.discardSpaces(ids: [space.id])
        }
    }
}
