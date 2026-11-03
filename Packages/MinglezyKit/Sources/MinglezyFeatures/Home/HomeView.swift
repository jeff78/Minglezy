import MinglezyCore
import Observation
import SwiftUI

@MainActor
@Observable
final class HomeModel {
    private(set) var recents: [Note] = []
    private(set) var hasLoaded = false

    /// Suit la base : la liste se met à jour toute seule à chaque modification.
    func observe(_ repository: NoteRepository) async {
        do {
            for try await notes in repository.observeRecent() {
                recents = notes
                hasLoaded = true
            }
        } catch {
            hasLoaded = true
        }
    }
}

/// Accueil : notes récentes (tâches du jour et favoris viendront avec les jalons suivants).
public struct HomeView: View {
    private let services: AppServices
    @State private var model = HomeModel()

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        Group {
            if model.recents.isEmpty {
                if model.hasLoaded {
                    ContentUnavailableView {
                        Label {
                            Text("Tout commence ici", bundle: .module)
                        } icon: {
                            Image(systemName: "house")
                        }
                    } description: {
                        Text("Appuie sur le bouton plus pour écrire ta première note.", bundle: .module)
                    }
                }
            } else {
                List {
                    Section {
                        ForEach(model.recents) { note in
                            NavigationLink(value: note) {
                                NoteRow(note: note)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    Task { try? await services.notes.trash(id: note.id) }
                                } label: {
                                    Label {
                                        Text("Supprimer", bundle: .module)
                                    } icon: {
                                        Image(systemName: "trash")
                                    }
                                }
                            }
                        }
                    } header: {
                        Text("Récentes", bundle: .module)
                    }
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .navigationTitle(Text("Accueil", bundle: .module))
        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task { await model.observe(services.notes) }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { HomeView(services: services) }
    }
}
