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

/// La corbeille : ce qui a été supprimé depuis moins de 30 jours, restaurable en un geste.
struct TrashView: View {
    let services: AppServices
    @State private var model = TrashModel()
    @State private var restores = 0

    var body: some View {
        Group {
            if !model.hasLoaded {
                Color.clear
            } else if model.contents.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("La corbeille est vide", bundle: .module)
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
                                row(icon: space.symbolName, title: space.name, deletedAt: space.deletedAt) {
                                    try? await services.trash.restoreSpace(id: space.id)
                                }
                            }
                        } header: {
                            Text("Espaces", bundle: .module)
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
                                row(icon: "note.text", title: NoteSummary(note: note).title, deletedAt: note.deletedAt) {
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
        .navigationTitle(Text("Corbeille", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: restores)
        .task { await model.observe(services.trash) }
    }

    private func row(icon: String, title: String, deletedAt: Date?, restore: @escaping () async -> Void) -> some View {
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
    }

    /// « Disparaît dans 12 jours », avec le bon accord.
    private func daysLeftText(deletedAt: Date) -> String {
        let elapsed = Calendar.current.dateComponents([.day], from: deletedAt, to: .now).day ?? 0
        let left = max(1, TrashRepository.retentionDays - elapsed)
        let french = Locale(identifier: "fr")
        return String(AttributedString(localized: "Disparaît dans ^[\(left) jour](inflect: true)", locale: french).characters)
    }
}
