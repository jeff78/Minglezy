import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI

/// Suit la recherche en cours. Les résultats arrivent un instant après la dernière frappe,
/// et une frappe de plus annule la recherche précédente.
@MainActor
@Observable
final class SearchModel {
    private(set) var results: [SearchResult] = []
    /// Le texte auquel correspondent les résultats affichés.
    private(set) var resultsQuery = ""

    func run(_ text: String, repository: SearchRepository) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            results = []
            resultsQuery = ""
            return
        }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let found = (try? await repository.search(query)) ?? []
        guard !Task.isCancelled else { return }
        results = found
        resultsQuery = query
    }
}

/// Ce qui relance la recherche : le texte tapé, ou le retour d'une feuille qui a pu modifier un résultat.
private struct SearchKey: Equatable {
    let text: String
    let refresh: Int
}

/// Recherche plein texte dans les notes et les tâches, sans connexion, sans tenir compte des accents.
public struct SearchView: View {
    private let services: AppServices
    @State private var query = ""
    @State private var model = SearchModel()
    @State private var editingTask: TaskItem?
    @State private var refresh = 0
    @State private var showsSettings = false

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        Group {
            if trimmed.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Retrouve tout", bundle: .module)
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                } description: {
                    Text("Cherche un mot dans tes notes et tes tâches, même sans connexion.", bundle: .module)
                }
            } else if model.resultsQuery == trimmed, model.results.isEmpty {
                ContentUnavailableView.search(text: trimmed)
            } else {
                List {
                    section(Text("Notes", bundle: .module), results: model.results.filter(\.isNote))
                    section(Text("Tâches", bundle: .module), results: model.results.filter { !$0.isNote })
                }
            }
        }
        .navigationTitle(Text("Recherche", bundle: .module))
        .toolbar { SettingsToolbarItem(isPresented: $showsSettings) }
        .settingsSheet(isPresented: $showsSettings, services: services)
        .searchable(text: $query, prompt: Text("Notes et tâches", bundle: .module))
        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task(id: SearchKey(text: query, refresh: refresh)) {
            await model.run(query, repository: services.search)
        }
        .sheet(
            item: $editingTask,
            onDismiss: { refresh += 1 },
            content: { task in TaskEditorScreen(task: task, services: services, isNew: false) }
        )
    }

    @ViewBuilder
    private func section(_ title: Text, results: [SearchResult]) -> some View {
        if !results.isEmpty {
            Section {
                ForEach(results) { result in
                    switch result.item {
                    case .note(let note):
                        NavigationLink(value: note) {
                            SearchResultRow(result: result)
                        }
                    case .task(let task):
                        Button {
                            editingTask = task
                        } label: {
                            SearchResultRow(result: result)
                        }
                        .foregroundStyle(.primary)
                    }
                }
            } header: {
                title
            }
        }
    }
}

extension SearchResult {
    fileprivate var isNote: Bool {
        if case .note = item { return true }
        return false
    }
}

/// Une ligne de résultat : le titre et un extrait, avec les mots trouvés en valeur.
struct SearchResultRow: View {
    let result: SearchResult

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.readableSecondary)
                .frame(width: 24)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .adaptiveLineLimit(1)
                if !snippet.isEmpty {
                    Text(SearchHighlight.attributed(snippet))
                        .font(.subheadline)
                        .foregroundStyle(.readableSecondary)
                        .adaptiveLineLimit(2)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        switch result.item {
        case .note: "note.text"
        case .task(let task): task.status == .done ? "checkmark.circle" : "checklist"
        }
    }

    /// Le titre, avec les mots trouvés en valeur. Une note sans titre prend sa première ligne.
    private var title: AttributedString {
        if case .note(let note) = result.item, note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return AttributedString(NoteSummary(note: note).title)
        }
        return SearchHighlight.attributed(result.title)
    }

    private var snippet: String {
        result.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Transforme un texte où les mots trouvés sont encadrés par `SearchMarkup` en texte mis en forme.
enum SearchHighlight {
    static func attributed(_ markup: String) -> AttributedString {
        var result = AttributedString()
        var buffer = ""
        var highlighted = false

        func flush() {
            guard !buffer.isEmpty else { return }
            var piece = AttributedString(buffer)
            if highlighted {
                piece.inlinePresentationIntent = .stronglyEmphasized
                piece.foregroundColor = .accentColor
            }
            result.append(piece)
            buffer = ""
        }

        for character in markup.replacingOccurrences(of: "\n", with: " ") {
            switch String(character) {
            case SearchMarkup.start:
                flush()
                highlighted = true
            case SearchMarkup.end:
                flush()
                highlighted = false
            default:
                buffer.append(character)
            }
        }
        flush()
        return result
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { SearchView(services: services) }
    }
}
