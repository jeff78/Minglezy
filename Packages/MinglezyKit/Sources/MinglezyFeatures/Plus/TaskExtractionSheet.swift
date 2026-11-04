import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI

@MainActor
@Observable
final class TaskExtractionModel {
    enum State: Equatable {
        case checking
        case unavailable(TaskExtractionAvailability)
        case reading
        case failed
        case found([ExtractedTask])
    }

    private(set) var state: State = .checking
    var selected: Set<UUID> = []
    private(set) var created = 0
    /// Vrai dès que la création commence, et jusqu'à la fermeture de l'écran : un second toucher sur le bouton,
    /// même pendant l'animation de fermeture, ne crée pas les tâches une deuxième fois.
    private(set) var isCreating = false

    let note: Note
    private let services: AppServices

    init(note: Note, services: AppServices) {
        self.note = note
        self.services = services
    }

    func start() async {
        let availability = services.taskExtractor.availability
        guard availability == .available else {
            state = .unavailable(availability)
            return
        }
        state = .reading
        do {
            let tasks = try await services.taskExtractor.extractTasks(from: note, now: .now)
            guard !Task.isCancelled else { return }
            selected = Set(tasks.map(\.id))
            state = .found(tasks)
        } catch {
            guard !Task.isCancelled else { return }
            state = .failed
        }
    }

    /// Crée les tâches cochées, reliées à la note d'origine et rangées dans son espace.
    /// Renvoie `false` si une création est déjà en cours.
    @discardableResult
    func createSelected() async -> Bool {
        guard !isCreating, case .found(let tasks) = state else { return false }
        isCreating = true
        let calendar = Calendar.current
        for task in tasks where selected.contains(task.id) {
            let item = TaskItem(
                title: task.title,
                dueAt: task.dueDate.map { calendar.startOfDay(for: $0) },
                spaceId: note.spaceId,
                sourceNoteId: note.id
            )
            try? await services.tasks.save(item)
            created += 1
        }
        return true
    }

    func toggle(_ task: ExtractedTask) {
        if selected.contains(task.id) { selected.remove(task.id) } else { selected.insert(task.id) }
    }
}

/// Les tâches repérées par l'IA dans une note, à cocher avant de les créer. Rien n'est créé sans accord.
struct TaskExtractionSheet: View {
    @State private var model: TaskExtractionModel
    @State private var done = 0
    @Environment(\.dismiss) private var dismiss

    init(note: Note, services: AppServices) {
        _model = State(initialValue: TaskExtractionModel(note: note, services: services))
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Text("Tâches repérées", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Fermer", bundle: .module)
                        }
                        .accessibilityIdentifier("extraction.close")
                    }
                }
        }
        .task { await model.start() }
        .sensoryFeedback(.success, trigger: done)
        .accessibilityIdentifier("extraction.sheet")
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .checking, .reading:
            VStack(spacing: 16) {
                ProgressView()
                Text("Je lis ta note sur ton iPhone. Cela peut prendre une demi-minute la première fois.", bundle: .module)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.readableSecondary)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityIdentifier("extraction.loading")
        case .unavailable(let reason):
            message(
                symbol: "wand.and.stars.inverse",
                title: Text("L'IA n'est pas disponible", bundle: .module),
                detail: unavailableText(reason)
            )
        case .failed:
            message(
                symbol: "exclamationmark.bubble",
                title: Text("Je n'ai pas réussi à lire cette note", bundle: .module),
                detail: Text(
                    "Elle est peut-être trop longue. Essaie sur un passage plus court, ou réessaie dans un instant.",
                    bundle: .module
                )
            )
        case .found(let tasks) where tasks.isEmpty:
            message(
                symbol: "checklist",
                title: Text("Aucune tâche trouvée", bundle: .module),
                detail: Text("Cette note ne contient pas d'action à faire. Tu peux toujours créer une tâche à la main.", bundle: .module)
            )
        case .found(let tasks):
            list(tasks)
        }
    }

    private func list(_ tasks: [ExtractedTask]) -> some View {
        VStack(spacing: 0) {
            List {
                Section {
                    ForEach(tasks) { task in
                        Button {
                            model.toggle(task)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: model.selected.contains(task.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(model.selected.contains(task.id) ? Color.accentColor : .readableSecondary)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(task.title).foregroundStyle(.primary)
                                    if let due = task.dueDate {
                                        Text(due, format: .dateTime.day().month(.wide))
                                            .font(.caption)
                                            .foregroundStyle(.readableSecondary)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(model.selected.contains(task.id) ? .isSelected : [])
                        .accessibilityIdentifier("extraction.task")
                    }
                } footer: {
                    Text("Décoche ce que tu ne veux pas garder. Ta note reste telle quelle.", bundle: .module)
                }
            }
            Button {
                Task {
                    guard await model.createSelected() else { return }
                    done += 1
                    dismiss()
                }
            } label: {
                createLabel
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.selected.isEmpty || model.isCreating)
            .padding(16)
            .accessibilityIdentifier("extraction.create")
        }
    }

    private var createLabel: Text {
        switch model.selected.count {
        case 0: Text("Créer les tâches", bundle: .module)
        case 1: Text("Créer 1 tâche", bundle: .module)
        case let count: Text("Créer \(count) tâches", bundle: .module)
        }
    }

    private func message(symbol: String, title: Text, detail: Text) -> some View {
        ContentUnavailableView {
            Label {
                title
            } icon: {
                Image(systemName: symbol)
            }
        } description: {
            detail
        }
        .accessibilityIdentifier("extraction.message")
    }

    private func unavailableText(_ reason: TaskExtractionAvailability) -> Text {
        switch reason {
        case .notEnabled:
            Text("Apple Intelligence est éteint. Active-le dans les réglages de l'iPhone, puis réessaie.", bundle: .module)
        case .notReady:
            Text("Le modèle d'Apple Intelligence se prépare encore. Réessaie dans quelques minutes.", bundle: .module)
        case .available, .deviceNotEligible:
            Text(
                """
                Cet iPhone ne peut pas utiliser l'IA d'Apple. Tu peux transformer les cases à cocher d'une note en \
                tâches depuis son menu.
                """,
                bundle: .module
            )
        }
    }
}
