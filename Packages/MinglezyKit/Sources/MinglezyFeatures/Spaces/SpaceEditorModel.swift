import Foundation
import MinglezyCore
import Observation

/// État d'un dossier ou d'un projet en cours d'édition, avec enregistrement automatique.
///
/// Comme pour les tâches, rien n'est écrit tant que le nom est vide. Effacer le nom d'un espace
/// existant garde l'ancien nom, car un espace sans nom serait introuvable.
@MainActor
@Observable
final class SpaceEditorModel {
    var name: String { didSet { if name != oldValue { markDirty() } } }
    var kind: Space.Kind { didSet { if kind != oldValue { markDirty() } } }
    var status: Space.Status { didSet { if status != oldValue { markDirty() } } }
    var parentId: UUID? { didSet { if parentId != oldValue { markDirty() } } }
    /// Les espaces actuels, pour proposer les dossiers où ranger celui-ci.
    var overview = SpaceOverview()

    @ObservationIgnored private var space: Space
    @ObservationIgnored private var isPersisted: Bool
    @ObservationIgnored private var isDirty = false
    @ObservationIgnored private var isDeleted = false
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let services: AppServices

    init(space: Space, services: AppServices, isNew: Bool) {
        self.space = space
        self.services = services
        self.isPersisted = !isNew
        self.name = space.name
        self.kind = space.kind
        self.status = space.status
        self.parentId = space.parentId
    }

    var canDelete: Bool { isPersisted }

    /// Un dossier qui contient déjà des espaces ne peut ni devenir un projet ni descendre d'un niveau.
    var hasChildren: Bool { !overview.tree.children(of: space.id).isEmpty }

    /// Les dossiers où cet espace peut être rangé.
    var parentChoices: [Space] { overview.tree.parentChoices(for: space) }

    func update(_ overview: SpaceOverview) {
        self.overview = overview
        // Si le dossier d'origine est à la corbeille, l'espace est déjà à la racine.
        if let parentId, overview.tree.space(id: parentId) == nil { self.parentId = nil }
    }

    func markDirty() {
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await self?.flush()
        }
    }

    func flush() async {
        guard isDirty, !isDeleted else { return }
        isDirty = false
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        space.name = trimmed
        space.kind = kind
        // Un dossier reste « actif » : le statut n'a de sens que pour un projet.
        space.status = kind == .project ? status : .active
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
        if isPersisted {
            try? await services.spaces.trash(id: space.id)
        }
    }
}
