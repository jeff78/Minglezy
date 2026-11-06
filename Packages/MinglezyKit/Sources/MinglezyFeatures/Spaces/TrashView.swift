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

/// « Supprimées récemment » : ce qui a été supprimé depuis moins de 30 jours, restaurable en un geste. Une note peut aussi
/// en être supprimée pour de bon, et le tout peut être vidé (décision D80).
struct TrashView: View {
    let services: AppServices
    @State private var model = TrashModel()
    @State private var restores = 0
    @State private var pendingNoteDeletion: Note?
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
            } else {
                List {
                    if !model.contents.spaces.isEmpty {
                        Section {
                            ForEach(model.contents.spaces) { space in
                                row(icon: "folder", title: space.name, deletedAt: space.deletedAt) {
                                    try? await services.trash.restoreSpace(id: space.id)
                                }
                            }
                        } header: {
                            Text("Dossiers", bundle: .module)
                        }
                    }
                    if !model.contents.tasks.isEmpty {
                        Section {
                            ForEach(model.contents.tasks) { task in
                                row(icon: "checklist", title: task.title, deletedAt: task.deletedAt) {
                                    try? await services.trash.restoreTask(id: task.id)
                                }
                            }
                        } header: {
                            Text("Tâches", bundle: .module)
                        }
                    }
                    if !model.contents.notes.isEmpty {
                        Section {
                            ForEach(model.contents.notes) { note in
                                row(
                                    icon: "note.text",
                                    title: NoteSummary(note: note).title,
                                    deletedAt: note.deletedAt,
                                    deletePermanently: { pendingNoteDeletion = note }
                                ) {
                                    try? await services.trash.restoreNote(id: note.id)
                                }
                            }
                        } header: {
                            Text("Notes", bundle: .module)
                        }
                    }
                }
            }
        }
        .navigationTitle(Text("Supprimées récemment", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !model.contents.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        confirmingEmpty = true
                    } label: {
                        Text("Tout supprimer", bundle: .module)
                    }
                    .accessibilityIdentifier("trash.empty")
                }
            }
        }
        .confirmationDialog(
            Text("Supprimer pour de bon ?", bundle: .module),
            isPresented: $confirmingEmpty,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                Task { try? await services.trash.emptyAll() }
            } label: {
                Text("Tout supprimer", bundle: .module)
            }
        } message: {
            Text("Tu ne pourras plus les récupérer.", bundle: .module)
        }
        .confirmationDialog(
            Text("Supprimer cette note pour de bon ?", bundle: .module),
            isPresented: Binding(get: { pendingNoteDeletion != nil }, set: { if !$0 { pendingNoteDeletion = nil } }),
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                if let note = pendingNoteDeletion {
                    Task { try? await services.trash.deleteNotesPermanently(ids: [note.id]) }
                }
                pendingNoteDeletion = nil
            } label: {
                Text("Supprimer pour de bon", bundle: .module)
            }
        } message: {
            Text("Tu ne pourras plus la récupérer.", bundle: .module)
        }
        .sensoryFeedback(.success, trigger: restores)
        .task { await model.observe(services.trash) }
    }

    private func row(
        icon: String,
        title: String,
        deletedAt: Date?,
        deletePermanently: (() -> Void)? = nil,
        restore: @escaping () async -> Void
    ) -> some View {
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
            Button {
                Task {
                    await restore()
                    restores += 1
                }
            } label: {
                Text("Restaurer", bundle: .module)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .accessibilityLabel(Text("Restaurer \(title)", bundle: .module))
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button {
                Task {
                    await restore()
                    restores += 1
                }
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
            if let deletePermanently {
                Button(role: .destructive) {
                    deletePermanently()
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

    /// « Disparaît dans 12 jours », avec le bon accord.
    private func daysLeftText(deletedAt: Date) -> String {
        let elapsed = Calendar.current.dateComponents([.day], from: deletedAt, to: .now).day ?? 0
        let left = max(1, TrashRepository.retentionDays - elapsed)
        let french = Locale(identifier: "fr")
        return String(AttributedString(localized: "Disparaît dans ^[\(left) jour](inflect: true)", locale: french).characters)
    }
}
