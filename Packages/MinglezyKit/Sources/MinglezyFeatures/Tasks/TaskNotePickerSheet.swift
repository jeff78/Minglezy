import MinglezyCore
import SwiftUI

/// Choisir une note qui existe déjà pour la lier à une tâche (D69). Sans recherche, les notes récentes. Avec une
/// recherche, les notes qui correspondent, dans toute la base.
struct TaskNotePickerSheet: View {
    let services: AppServices
    let onPick: (Note) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var notes: [Note] = []
    @State private var hasLoaded = false

    var body: some View {
        NavigationStack {
            Group {
                if !hasLoaded {
                    // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                    Color.clear
                } else if notes.isEmpty {
                    if trimmedQuery.isEmpty {
                        ContentUnavailableView {
                            Label {
                                Text("Aucune note", bundle: .module)
                            } icon: {
                                Image(systemName: "note.text")
                            }
                        } description: {
                            Text("Écris une note pour pouvoir la lier à une tâche.", bundle: .module)
                        }
                    } else {
                        ContentUnavailableView.search(text: trimmedQuery)
                    }
                } else {
                    List(notes) { note in
                        Button {
                            onPick(note)
                            dismiss()
                        } label: {
                            NoteRow(note: note)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("task.notePicker.row")
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Chercher une note", bundle: .module))
            .navigationTitle(Text("Lier une note", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // La croix du système, comme dans les apps d'Apple (D133).
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier("task.notePicker.close")
                }
            }
            .task(id: trimmedQuery) { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func load() async {
        defer { hasLoaded = true }
        if trimmedQuery.isEmpty {
            // Les notes récentes ; la liste s'arrête à la première lecture, pas besoin de suivre la base ici.
            do {
                for try await recents in services.notes.observeRecent(limit: 100) {
                    notes = recents
                    return
                }
            } catch {
                notes = []
            }
        } else {
            // Le texte des images et des PDF n'est cherché qu'avec Minglezy Plus, ici comme dans l'onglet Recherche (D127).
            let includesMedia = await services.entitlements.canUse(.attachmentTextSearch)
            let found = (try? await services.search.search(trimmedQuery, limit: 50, includingMediaText: includesMedia)) ?? []
            notes = found.compactMap { result in
                if case .note(let note) = result.item { note } else { nil }
            }
        }
    }
}
