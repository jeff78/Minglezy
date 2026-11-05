import MinglezyCore
import Observation
import SwiftUI

@MainActor
@Observable
final class NotesListModel {
    private(set) var recents: [Note] = []
    private(set) var favoriteNotes: [Note] = []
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

    func observeFavoriteNotes(_ repository: NoteRepository) async {
        do {
            for try await notes in repository.observeFavorites() {
                favoriteNotes = notes
            }
        } catch {
            favoriteNotes = []
        }
    }
}

/// Notes : les favorites, puis les notes récentes. Les tâches ont leur onglet.
public struct NotesView: View {
    private let services: AppServices
    @State private var model = NotesListModel()
    @State private var moving: MoveTarget?
    @State private var showsSettings = false

    public init(services: AppServices) {
        self.services = services
    }

    public var body: some View {
        Group {
            if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else if model.recents.isEmpty && model.favoriteNotes.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Tout commence ici", bundle: .module)
                    } icon: {
                        Image(systemName: "note.text")
                    }
                } description: {
                    Text("Appuie sur le bouton plus pour écrire ta première note.", bundle: .module)
                }
            } else {
                List {
                    if !model.favoriteNotes.isEmpty {
                        Section {
                            ForEach(model.favoriteNotes) { note in noteRow(note) }
                        } header: {
                            Text("Favoris", bundle: .module)
                        }
                    }
                    if !model.recents.isEmpty {
                        Section {
                            ForEach(model.recents) { note in noteRow(note) }
                        } header: {
                            Text("Récentes", bundle: .module)
                        }
                    }
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .navigationTitle(Text("Notes", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showsSettings = true
                } label: {
                    Label {
                        Text("Réglages", bundle: .module)
                    } icon: {
                        Image(systemName: "gearshape")
                    }
                }
                .accessibilityIdentifier("notes.settings")
            }
        }
        .sheet(isPresented: $showsSettings) {
            SettingsView(services: services)
        }
        .navigationDestination(for: Note.self) { note in
            NoteEditorView(note: note, services: services)
        }
        .task { await model.observe(services.notes) }
        .task { await model.observeFavoriteNotes(services.notes) }
        .moveSheet($moving, services: services)
    }

    private func noteRow(_ note: Note) -> some View {
        NavigationLink(value: note) {
            NoteRow(note: note)
        }
        .noteActions(note, services: services, moving: $moving)
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { NotesView(services: services) }
    }
}
