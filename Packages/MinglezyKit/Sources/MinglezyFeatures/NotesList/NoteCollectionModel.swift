import MinglezyCore
import Observation
import SwiftUI

/// Comment une liste de notes s'affiche : en lignes, ou en vignettes.
enum NoteLayout: String, CaseIterable {
    case list, gallery
}

/// Ce qui est retenu d'un lancement à l'autre : le tri et l'affichage (décision D80). Le filtre, lui, ne l'est pas : un
/// filtre oublié cacherait des notes sans que l'utilisateur sache pourquoi (même raison que D59).
enum NoteListPreferences {
    private static let sortKey = "notesSort"
    static let layoutKey = "notesLayout"
    /// L'affichage de départ (D108) : la galerie.
    static let standardLayout = NoteLayout.gallery

    static var sort: NoteSort {
        get {
            UserDefaults.standard.data(forKey: sortKey).flatMap { try? JSONDecoder().decode(NoteSort.self, from: $0) } ?? NoteSort()
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: sortKey) }
    }

    static var layout: NoteLayout {
        get { UserDefaults.standard.string(forKey: layoutKey).flatMap(NoteLayout.init(rawValue:)) ?? standardLayout }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: layoutKey) }
    }
}

/// Suit les notes et les dossiers, applique le filtre et le tri, et garde les groupes à afficher.
@MainActor
@Observable
final class NoteCollectionModel {
    private(set) var items: [NoteListItem] = [] { didSet { refresh() } }
    // Les dossiers sont relus à chaque changement de note : on ne refait le filtre et le tri que s'ils ont vraiment changé (D147).
    private(set) var tree = SpaceTree() { didSet { if tree != oldValue { refresh() } } }
    private(set) var hasLoaded = false
    private(set) var sections: [NoteSection] = []
    private(set) var matchCount = 0

    var filter = NoteFilter() { didSet { refresh() } }
    var sort = NoteListPreferences.sort {
        didSet {
            NoteListPreferences.sort = sort
            refresh()
        }
    }
    var layout = NoteListPreferences.layout {
        didSet { NoteListPreferences.layout = layout }
    }

    /// Les étiquettes de toutes les notes, pour les proposer dans le filtre.
    var tags: [TagCount] { TagCount.counts(in: items) }

    /// Aucune note du tout (avant tout filtre).
    var isEmptyLibrary: Bool { hasLoaded && items.isEmpty }

    func observeNotes(_ repository: NoteRepository) async {
        do {
            for try await items in repository.observeListItems() {
                self.items = items
                hasLoaded = true
            }
        } catch {
            hasLoaded = true
        }
    }

    func observeSpaces(_ repository: SpaceRepository) async {
        do {
            for try await overview in repository.observeOverview() {
                tree = overview.tree
            }
        } catch {
            tree = SpaceTree()
        }
    }

    private func refresh() {
        let matching = filter.apply(to: items, tree: tree)
        matchCount = matching.count
        sections = sort.sections(matching)
    }

    /// La date que la liste montre sur chaque ligne : celle sur laquelle elle est triée.
    func date(of item: NoteListItem) -> Date {
        sort.key == .created ? item.createdAt : item.updatedAt
    }
}

/// Pour ouvrir une note dans la pile de navigation. La liste ne connaît que le début des notes : la note entière est lue
/// à l'ouverture.
struct NoteRoute: Hashable {
    let id: UUID
}

/// Pour ouvrir une étiquette ou un dossier intelligent dans la pile de navigation.
struct TagRoute: Hashable {
    let tag: String
}

struct SmartFolderRoute: Hashable {
    let id: UUID
}

/// Lit la note puis l'ouvre dans l'éditeur.
struct NoteRouteView: View {
    let id: UUID
    let services: AppServices
    @State private var note: Note?

    var body: some View {
        Group {
            if let note {
                NoteEditorView(note: note, services: services)
            } else {
                Color.clear
            }
        }
        .task { note = try? await services.notes.note(id: id) }
    }
}

extension NoteSection.Kind {
    /// L'en-tête du groupe.
    var title: Text {
        switch self {
        case .pinned: Text("Épinglées", bundle: .module)
        case .today: Text("Aujourd'hui", bundle: .module)
        case .lastWeek: Text("7 derniers jours", bundle: .module)
        case .lastMonth: Text("30 derniers jours", bundle: .module)
        case .all: Text("Notes", bundle: .module)
        case .year(let year): Text(verbatim: String(year))
        case .month(let year, let month):
            Text(verbatim: Calendar.current.date(from: DateComponents(year: year, month: month))?
                .formatted(.dateTime.month(.wide)).localizedCapitalized ?? "")
        }
    }
}

extension NoteFilter.Window {
    var label: Text {
        switch self {
        case .today: Text("Aujourd'hui", bundle: .module)
        case .week: Text("7 derniers jours", bundle: .module)
        case .month: Text("30 derniers jours", bundle: .module)
        case .year: Text("12 derniers mois", bundle: .module)
        }
    }
}
