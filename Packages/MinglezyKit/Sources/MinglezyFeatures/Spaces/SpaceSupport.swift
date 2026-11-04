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

extension Space {
    /// L'icône d'un dossier, d'un projet en cours ou d'un projet terminé.
    var symbolName: String {
        switch kind {
        case .folder: "folder"
        case .project: status == .done ? "checkmark.circle" : "target"
        }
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

/// Une ligne de la liste des espaces : icône, nom et contenu.
struct SpaceRow: View {
    let space: Space
    let noteCount: Int
    let taskCount: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: space.symbolName)
                .font(.title3)
                .foregroundStyle(space.status == .done ? Color.secondary : Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(space.name)
                    .foregroundStyle(space.status == .done ? .secondary : .primary)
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

/// Pour ouvrir la corbeille dans la pile de navigation.
struct TrashRoute: Hashable {}
