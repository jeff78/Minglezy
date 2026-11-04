import MinglezyCore
import Observation
import SwiftUI

/// Garde la suggestion en cours d'affichage. Une seule à la fois : une nouvelle remplace l'ancienne.
@MainActor
@Observable
public final class SuggestionCenter {
    public private(set) var current: Suggestion?

    public init() {}

    func present(_ suggestion: Suggestion) {
        current = suggestion
    }

    func clear() {
        current = nil
    }
}

/// Le bandeau discret qui propose une suggestion. Il se ferme tout seul au bout de quelques secondes,
/// et ce qui est ignoré ne revient pas pour la même note.
public struct SuggestionBanner: View {
    private let center: SuggestionCenter
    private let services: AppServices
    @State private var accepted = 0

    public init(center: SuggestionCenter, services: AppServices) {
        self.center = center
        self.services = services
    }

    public var body: some View {
        Group {
            if let suggestion = center.current {
                HStack(spacing: 12) {
                    Image(systemName: Self.symbol(for: suggestion))
                        .font(.title3)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    message(for: suggestion)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button {
                        accept(suggestion)
                    } label: {
                        actionLabel(for: suggestion)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .accessibilityIdentifier("suggestion.accept")
                    Button {
                        ignore(suggestion)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.footnote.weight(.semibold))
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Ignorer", bundle: .module))
                    .accessibilityIdentifier("suggestion.ignore")
                }
                .padding(.vertical, 10)
                .padding(.leading, 16)
                .padding(.trailing, 8)
                .glassEffect(in: .rect(cornerRadius: 24))
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("suggestion.banner")
                // Sans réponse, la suggestion s'efface et ne revient pas pour cette note.
                .task(id: suggestion.id) {
                    try? await Task.sleep(for: .seconds(12))
                    guard !Task.isCancelled else { return }
                    ignore(suggestion)
                }
            }
        }
        .animation(.smooth, value: center.current)
        .sensoryFeedback(.success, trigger: accepted)
    }

    private func accept(_ suggestion: Suggestion) {
        center.clear()
        Task {
            try? await services.suggestions.accept(suggestion)
            accepted += 1
        }
    }

    private func ignore(_ suggestion: Suggestion) {
        guard center.current == suggestion else { return }
        services.suggestions.ignore(suggestion)
        center.clear()
    }

    private static func symbol(for suggestion: Suggestion) -> String {
        switch suggestion.kind {
        case .moveToSpace: "folder"
        case .createTasks: "checklist"
        case .createTask: "calendar.badge.plus"
        }
    }

    private func message(for suggestion: Suggestion) -> Text {
        switch suggestion.kind {
        case .moveToSpace(_, let name):
            Text("Ranger cette note dans « \(name) » ?", bundle: .module)
        case .createTasks(let titles) where titles.count == 1:
            Text("Transformer cette case à cocher en tâche ?", bundle: .module)
        case .createTasks(let titles):
            Text("Transformer ces \(titles.count) cases à cocher en tâches ?", bundle: .module)
        case .createTask(_, let date):
            Text("Créer une tâche pour le \(Self.dayText(date)) ?", bundle: .module)
        }
    }

    private func actionLabel(for suggestion: Suggestion) -> Text {
        switch suggestion.kind {
        case .moveToSpace: Text("Ranger", bundle: .module)
        case .createTasks: Text("Transformer", bundle: .module)
        case .createTask: Text("Créer", bundle: .module)
        }
    }

    /// « 14 mai », avec l'année seulement si ce n'est pas l'année en cours.
    private static func dayText(_ date: Date) -> String {
        let sameYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
        let style: Date.FormatStyle = sameYear ? .dateTime.day().month(.wide) : .dateTime.day().month(.wide).year()
        return date.formatted(style.locale(Locale(identifier: "fr")))
    }
}
