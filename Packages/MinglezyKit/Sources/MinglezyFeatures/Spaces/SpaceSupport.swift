import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI

/// Suit tous les espaces dans la base, avec leurs effectifs.
@MainActor
@Observable
final class SpaceOverviewModel {
    private(set) var overview = SpaceOverview()
    private(set) var hasLoaded = false

    func observe(_ repository: SpaceRepository) async {
        do {
            for try await overview in repository.observeOverview() {
                self.overview = overview
                hasLoaded = true
            }
        } catch {
            hasLoaded = true
        }
    }
}

extension AppServices {
    /// L'espace, s'il existe et n'est pas à la corbeille.
    func liveSpace(id: UUID?) async -> Space? {
        guard let id, let space = try? await spaces.space(id: id), space.deletedAt == nil else { return nil }
        return space
    }
}

/// « 2 notes, 3 tâches » : seuls les effectifs non nuls sont écrits, avec le bon accord.
enum SpaceCountText {
    static func summary(notes: Int, tasks: Int) -> String? {
        let french = Locale(identifier: "fr")
        var parts: [String] = []
        if notes > 0 {
            parts.append(String(AttributedString(localized: "^[\(notes) note](inflect: true)", locale: french).characters))
        }
        if tasks > 0 {
            parts.append(String(AttributedString(localized: "^[\(tasks) tâche](inflect: true)", locale: french).characters))
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

/// Une ligne de la liste des dossiers : icône, nom et contenu.
struct SpaceRow: View {
    let space: Space
    let noteCount: Int
    let taskCount: Int
    var isPinned = false
    /// Le dossier est partagé, par soi ou avec soi (décision D113).
    var isShared = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(space.name)
                    if isShared {
                        Image(systemName: "person.2.fill")
                            .font(.caption)
                            .foregroundStyle(.readableSecondary)
                            .accessibilityLabel(Text("Partagé", bundle: .module))
                    }
                    if isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .accessibilityLabel(Text("Épinglé", bundle: .module))
                    }
                }
                if let summary = SpaceCountText.summary(notes: noteCount, tasks: taskCount) {
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Pour ouvrir un espace dans la pile de navigation.
struct SpaceRoute: Hashable {
    let id: UUID
}

/// Les notes et les dossiers intelligents que la liste des dossiers montre en plus des dossiers : les étiquettes et les
/// dossiers intelligents avec leur effectif (décisions D80 et D81).
@MainActor
@Observable
final class SpaceLibraryModel {
    private(set) var tags: [TagCount] = []
    private(set) var smartFolders: [SmartFolder] = []
    private var items: [NoteListItem] = []
    private var tree = SpaceTree()

    func observeNotes(_ repository: NoteRepository) async {
        do {
            for try await items in repository.observeListItems() {
                self.items = items
                tags = TagCount.counts(in: items)
            }
        } catch {}
    }

    func observeSmartFolders(_ repository: SmartFolderRepository) async {
        do {
            for try await folders in repository.observeAll() { smartFolders = folders }
        } catch {}
    }

    func update(tree: SpaceTree) {
        self.tree = tree
    }

    /// Le nombre de notes que montre un dossier intelligent.
    func count(of folder: SmartFolder) -> Int {
        folder.filter.apply(to: items, tree: tree).count
    }

    /// Les notes qu'on peut filtrer, pour proposer les étiquettes dans la création d'un dossier intelligent.
    var allTags: [TagCount] { tags }
    var allTree: SpaceTree { tree }
}

/// Pour ouvrir la corbeille dans la pile de navigation.
struct TrashRoute: Hashable {}
