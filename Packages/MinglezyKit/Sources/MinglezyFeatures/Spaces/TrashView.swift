import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI

@MainActor
@Observable
final class TrashModel {
    private(set) var contents = TrashContents()
    private(set) var hasLoaded = false

    func observe(_ repository: TrashRepository) async {
        do {
            for try await contents in repository.observe() {
                self.contents = contents
                hasLoaded = true
            }
        } catch {
            hasLoaded = true
        }
    }
}

/// Un élément de la corbeille, avec son genre : une note, une tâche et un dossier peuvent porter le même identifiant
/// dans des tables différentes, et la sélection doit les distinguer.
private enum TrashKey: Hashable {
    case note(UUID)
    case task(UUID)
    case space(UUID)
}

extension TrashSelection {
    fileprivate init(_ keys: some Sequence<TrashKey>) {
        self.init()
        for key in keys {
            switch key {
            case .note(let id): noteIds.insert(id)
            case .task(let id): taskIds.insert(id)
            case .space(let id): spaceIds.insert(id)
            }
        }
    }
}

/// « Supprimées récemment » : ce qui a été supprimé depuis moins de 30 jours. Chaque élément se restaure en un geste ou se
/// supprime pour de bon, un par un ou plusieurs à la fois avec « Sélectionner », et le tout peut être vidé (décisions D80 et D100).
struct TrashView: View {
    let services: AppServices
    @State private var model = TrashModel()
    @State private var restores = 0
    @State private var isSelecting = false
    @State private var selection = Set<TrashKey>()
    /// Ce qui attend la confirmation de la suppression définitive.
    @State private var pendingDeletion: TrashSelection?
    @State private var confirmingEmpty = false

    var body: some View {
        Group {
            if !model.hasLoaded {
                Color.clear
            } else if model.contents.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Rien n'a été supprimé récemment", bundle: .module)
                    } icon: {
                        Image(systemName: "trash")
                    }
                } description: {
                    Text("Ce que tu supprimes reste ici 30 jours, au cas où.", bundle: .module)
                }
            } else if isSelecting {
                List(selection: $selection) {
                    sections
                }
                .environment(\.editMode, .constant(.active))
            } else {
                List {
                    sections
                }
            }
        }
        .navigationTitle(Text("Supprimées récemment", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        // La barre d'onglets se cache pendant la sélection, comme dans les notes.
        .toolbarVisibility(isSelecting ? .hidden : .automatic, for: .tabBar)
        .onChange(of: allKeys) { _, keys in
            // Un élément restauré ou supprimé ailleurs ne reste pas choisi.
            selection.formIntersection(keys)
            if keys.isEmpty { stopSelecting() }
        }
        .confirmationDialog(
            Text("Supprimer pour de bon ?", bundle: .module),
            isPresented: $confirmingEmpty,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                Task { try? await services.trash.emptyAll() }
                stopSelecting()
            } label: {
                Text("Tout supprimer", bundle: .module)
            }
        } message: {
            Text("Tu ne pourras plus les récupérer.", bundle: .module)
        }
        .confirmationDialog(
            Text("Supprimer pour de bon ?", bundle: .module),
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { chosen in
            Button(role: .destructive) {
                Task { try? await services.trash.deletePermanently(chosen) }
                stopSelecting()
            } label: {
                if chosen.count == 1 {
                    Text("Supprimer pour de bon", bundle: .module)
                } else {
                    Text("Supprimer \(chosen.count) éléments pour de bon", bundle: .module)
                }
            }
        } message: { _ in
            Text("Tu ne pourras pas revenir en arrière.", bundle: .module)
        }
        .sensoryFeedback(.success, trigger: restores)
        .task { await model.observe(services.trash) }
    }

    // MARK: - Contenu

    @ViewBuilder
    private var sections: some View {
        if !model.contents.spaces.isEmpty {
            Section {
                ForEach(model.contents.spaces) { space in
                    row(.space(space.id), icon: "folder", title: space.name, deletedAt: space.deletedAt)
                }
            } header: {
                Text("Dossiers", bundle: .module)
            }
        }
        if !model.contents.tasks.isEmpty {
            Section {
                ForEach(model.contents.tasks) { task in
                    row(.task(task.id), icon: "checklist", title: task.title, deletedAt: task.deletedAt)
                }
            } header: {
                Text("Tâches", bundle: .module)
            }
        }
        if !model.contents.notes.isEmpty {
            Section {
                ForEach(model.contents.notes) { note in
                    row(.note(note.id), icon: "note.text", title: NoteSummary(note: note).title, deletedAt: note.deletedAt)
                }
            } header: {
                Text("Notes", bundle: .module)
            }
        }
    }

    private var allKeys: Set<TrashKey> {
        let contents = model.contents
        return Set(contents.spaces.map { TrashKey.space($0.id) })
            .union(contents.tasks.map { TrashKey.task($0.id) })
            .union(contents.notes.map { TrashKey.note($0.id) })
    }

    @ViewBuilder
    private func row(_ key: TrashKey, icon: String, title: String, deletedAt: Date?) -> some View {
        let label = rowLabel(icon: icon, title: title, deletedAt: deletedAt)
        if isSelecting {
            label.tag(key)
        } else {
            HStack(spacing: 12) {
                label
                Button {
                    restore(TrashSelection([key]))
                } label: {
                    Text("Restaurer", bundle: .module)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel(Text("Restaurer \(title)", bundle: .module))
            }
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    restore(TrashSelection([key]))
                } label: {
                    Label {
                        Text("Restaurer", bundle: .module)
                    } icon: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                }
                .tint(.green)
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) {
                    pendingDeletion = TrashSelection([key])
                } label: {
                    Label {
                        Text("Supprimer", bundle: .module)
                    } icon: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
    }

    private func rowLabel(icon: String, title: String, deletedAt: Date?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.readableSecondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .adaptiveLineLimit(1)
                if let deletedAt {
                    Text(daysLeftText(deletedAt: deletedAt))
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                }
            }
            Spacer(minLength: 8)
        }
    }
}

extension TrashView {
    // MARK: - Barre d'outils

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    selectionMenu
                } label: {
                    Label {
                        Text("Actions", bundle: .module)
                    } icon: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                .accessibilityIdentifier("trash.selection.actions")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    stopSelecting()
                } label: {
                    Text("OK", bundle: .module)
                }
                .accessibilityIdentifier("trash.selection.done")
            }
        } else if !model.contents.isEmpty {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        isSelecting = true
                    } label: {
                        Label {
                            Text("Sélectionner", bundle: .module)
                        } icon: {
                            Image(systemName: "checkmark.circle")
                        }
                    }
                    .accessibilityIdentifier("trash.select")
                    Button(role: .destructive) {
                        confirmingEmpty = true
                    } label: {
                        Label {
                            Text("Tout supprimer", bundle: .module)
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                    .accessibilityIdentifier("trash.empty")
                } label: {
                    Label {
                        Text("Options", bundle: .module)
                    } icon: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
                .accessibilityIdentifier("trash.options")
            }
        }
    }

    @ViewBuilder
    private var selectionMenu: some View {
        let chosen = TrashSelection(selection)
        Button {
            selection = allKeys
        } label: {
            Label {
                Text("Tout sélectionner", bundle: .module)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
        }
        Button {
            restore(chosen)
        } label: {
            Label {
                Text("Restaurer", bundle: .module)
            } icon: {
                Image(systemName: "arrow.uturn.backward")
            }
        }
        .disabled(chosen.isEmpty)
        .accessibilityIdentifier("trash.selection.restore")
        Button(role: .destructive) {
            pendingDeletion = chosen
        } label: {
            Label {
                Text("Supprimer pour de bon", bundle: .module)
            } icon: {
                Image(systemName: "trash")
            }
        }
        .disabled(chosen.isEmpty)
        .accessibilityIdentifier("trash.selection.delete")
    }

    // MARK: - Actions

    private func restore(_ chosen: TrashSelection) {
        Task {
            try? await services.trash.restore(chosen)
            restores += 1
        }
        stopSelecting()
    }

    private func stopSelecting() {
        isSelecting = false
        selection = []
    }

    /// « Disparaît dans 12 jours », avec le bon accord.
    private func daysLeftText(deletedAt: Date) -> String {
        let elapsed = Calendar.current.dateComponents([.day], from: deletedAt, to: .now).day ?? 0
        let left = max(1, TrashRepository.retentionDays - elapsed)
        let french = Locale(identifier: "fr")
        return String(AttributedString(localized: "Disparaît dans ^[\(left) jour](inflect: true)", locale: french).characters)
    }
}
