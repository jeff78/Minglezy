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
    /// Combien de notes de plus seraient trouvées avec Plus, par le texte d'une image ou d'un PDF (décision D127).
    private(set) var hiddenMediaMatches = 0

    func run(_ text: String, repository: SearchRepository, includingMediaText: Bool) async {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            results = []
            resultsQuery = ""
            hiddenMediaMatches = 0
            return
        }
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let found = (try? await repository.search(query, includingMediaText: includingMediaText)) ?? []
        // Sans Plus, on compte ce qui serait trouvé en plus, pour le dire sans le montrer.
        var hidden = 0
        if !includingMediaText {
            let all = (try? await repository.search(query, includingMediaText: true)) ?? []
            let shown = Set(found.map(\.id))
            hidden = all.filter { !shown.contains($0.id) }.count
        }
        guard !Task.isCancelled else { return }
        results = found
        hiddenMediaMatches = hidden
        resultsQuery = query
    }
}

/// Ce qui relance la recherche : le texte tapé, ou le retour d'une feuille qui a pu modifier un résultat.
private struct SearchKey: Equatable {
    let text: String
    let refresh: Int
    /// Vrai avec Plus : la recherche se relance quand l'abonnement change.
    let includesMediaText: Bool
}

/// Recherche plein texte dans les notes et les tâches, sans connexion, sans tenir compte des accents.
public struct SearchView: View {
    private let services: AppServices
    @State private var query = ""
    @State private var model = SearchModel()
    @State private var editingTask: TaskItem?
    @State private var refresh = 0
    @State private var tags: [TagCount] = []
    @State private var library = AttachmentLibrary()
    @State private var showsAllTags = false
    @State private var plusGate = PlusGate()

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        Group {
            if trimmed.isEmpty {
                if tags.isEmpty, library.entries.isEmpty {
                    SearchWelcome()
                } else {
                    browseList
                }
            } else if model.resultsQuery == trimmed, model.results.isEmpty {
                if model.hiddenMediaMatches > 0 {
                    ContentUnavailableView {
                        Label {
                            Text("Aucun résultat pour « \(trimmed) »", bundle: .module)
                        } icon: {
                            Image(systemName: "magnifyingglass")
                        }
                    } description: {
                        MediaMatchesHint()
                    } actions: {
                        MediaMatchesButton(gate: plusGate)
                    }
                } else {
                    ContentUnavailableView.search(text: trimmed)
                }
            } else {
                List {
                    section(Text("Notes", bundle: .module), results: model.results.filter(\.isNote))
                    section(Text("Tâches", bundle: .module), results: model.results.filter { !$0.isNote })
                    if model.hiddenMediaMatches > 0 {
                        Section {
                            MediaMatchesHint()
                            MediaMatchesButton(gate: plusGate)
                        }
                    }
                }
            }
        }
        .navigationTitle(Text("Recherche", bundle: .module))
        // Le champ reste visible en haut, même quand la liste des étiquettes et des pièces jointes défile : sans cela,
        // iOS le range sous le titre et il faut tirer la liste pour le trouver.
        .searchable(
            text: $query, placement: .navigationBarDrawer(displayMode: .always),
            prompt: Text("Notes, tâches et étiquettes", bundle: .module))
        .searchSuggestions { tagSuggestions }
        .navigationDestination(isPresented: $showsAllTags) {
            TagListView(tags: tags) { tag in
                showsAllTags = false
                query = NoteTags.display(tag) + " "
            }
        }
        .task { await observeTags() }
        .task { await library.observe(services.notes) }
        .task {
            // Du texte d'image lu pendant qu'on cherche doit apparaître sans retaper la recherche.
            do {
                for try await _ in services.search.observeAttachmentTextChanges() { refresh += 1 }
            } catch {}
        }
        .navigationDestination(for: AttachmentGroup.self) { group in
            AttachmentGroupView(group: group, library: library, services: services)
        }
        .navigationDestination(for: NoteRoute.self) { route in
            NoteRouteView(id: route.id, services: services)
        }
        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task(id: SearchKey(text: query, refresh: refresh, includesMediaText: plusGate.allows(.attachmentTextSearch))) {
            await model.run(query, repository: services.search, includingMediaText: plusGate.allows(.attachmentTextSearch))
        }
        .plusGated(by: plusGate, services: services)
        .sheet(
            item: $editingTask,
            onDismiss: { refresh += 1 },
            content: { task in TaskEditorScreen(task: task, services: services, isNew: false) }
        )
    }

    /// Ce qu'on propose quand rien n'est encore tapé : les étiquettes en pastilles, dont un toucher cherche les notes,
    /// et les pièces jointes par rubrique (décision D92).
    private var browseList: some View {
        List {
            if !tags.isEmpty { tagsSection }
            attachmentsSection
        }
    }

    @ViewBuilder
    private var attachmentsSection: some View {
        let groups = library.groups
        if !groups.isEmpty {
            Section {
                ForEach(groups, id: \.group) { entry in
                    NavigationLink(value: entry.group) {
                        HStack(spacing: 12) {
                            Image(systemName: entry.group.symbol)
                                .font(.title3)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 28)
                            entry.group.title
                            Spacer()
                            Text(entry.count, format: .number)
                                .foregroundStyle(.readableSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .accessibilityIdentifier("search.attachments.\(entry.group.rawValue)")
                }
            } header: {
                Text("Pièces jointes", bundle: .module)
            } footer: {
                if tags.isEmpty { hint }
            }
        }
    }

    private var hint: some View {
        Text(
            "Cherche un mot dans tes notes et tes tâches, même sans connexion. Écris un dièse pour chercher une étiquette.",
            bundle: .module
        )
    }

    private var tagsSection: some View {
        Section {
            let visible = TagCount.visible(from: tags)
            FlowLayout(spacing: 8) {
                ForEach(visible.shown) { entry in
                    Button {
                        query = NoteTags.display(entry.tag) + " "
                    } label: {
                        Text(NoteTags.display(entry.tag))
                            .font(.subheadline)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.accentColor.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("search.tag.\(entry.tag)")
                }
            }
            .padding(.vertical, 4)
            if visible.hidden > 0 {
                Button {
                    showsAllTags = true
                } label: {
                    HStack {
                        Text("Toutes les étiquettes (\(tags.count))", bundle: .module)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
                .foregroundStyle(.primary)
                .accessibilityIdentifier("search.tags.all")
            }
        } header: {
            Text("Étiquettes", bundle: .module)
        } footer: {
            hint
        }
    }

    /// Quand le dernier mot tapé commence par un dièse, les étiquettes qui y ressemblent sont proposées sous le champ.
    @ViewBuilder
    private var tagSuggestions: some View {
        if let last = query.split(whereSeparator: \.isWhitespace).last, last.hasPrefix("#"), !query.hasSuffix(" ") {
            let typed = last.dropFirst().folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            let prefix = String(query.dropLast(last.count))
            let matching = tags.filter {
                typed.isEmpty || $0.tag.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).hasPrefix(typed)
            }
            ForEach(matching.prefix(8)) { entry in
                Text(NoteTags.display(entry.tag))
                    .searchCompletion(prefix + NoteTags.display(entry.tag) + " ")
            }
        }
    }

    private func observeTags() async {
        do {
            for try await items in services.notes.observeListItems() {
                tags = TagCount.counts(in: items)
            }
        } catch {}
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
                if let foundIn = result.foundIn {
                    Label {
                        switch foundIn {
                        case .image: Text("Dans une image", bundle: .module)
                        case .document: Text("Dans un document", bundle: .module)
                        case .recording: Text("Dans un enregistrement", bundle: .module)
                        }
                    } icon: {
                        switch foundIn {
                        case .image: Image(systemName: "photo")
                        case .document: Image(systemName: "doc.text")
                        case .recording: Image(systemName: "waveform")
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.readableSecondary)
                }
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

/// L'écran de la recherche avant toute saisie, quand il n'y a encore ni étiquette ni pièce jointe à parcourir.
///
/// Il a l'allure d'un `ContentUnavailableView` sans en être un (D143). Sur cet onglet, il ne peut pas défiler comme les
/// autres écrans vides : un contenu qui défile cache le champ de recherche. Son texte s'arrête donc à la première taille
/// d'accessibilité, où il tient en entier, et son symbole disparaît aux tailles d'accessibilité. Un
/// `ContentUnavailableView` ainsi borné figeait l'app en russe : il cachait et remontrait son symbole sans fin.
private struct SearchWelcome: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 8) {
            if !dynamicTypeSize.isAccessibilitySize {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 48))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)
                    .accessibilityHidden(true)
            }
            Text("Retrouve tout", bundle: .module)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Text("Cherche un mot dans tes notes et tes tâches, même sans connexion.", bundle: .module)
                .foregroundStyle(.readableSecondary)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}
