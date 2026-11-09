import MinglezyCore
import SwiftUI

/// Tous les dossiers qui ont des tâches ouvertes, avec une recherche : le choix quand la rangée de puces n'en montre
/// qu'une partie (D67). Un appui choisit et ferme la feuille.
struct TaskFolderPickerSheet: View {
    let chips: TaskFolderChips
    @Binding var selection: TaskFolderFilter
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                if trimmedQuery.isEmpty {
                    Section {
                        row(.all, identifier: "all", count: chips.openCount) { Text("Toutes", bundle: .module) }
                        if chips.hasUnfiled {
                            row(.unfiled, identifier: "unfiled", count: chips.unfiledCount) {
                                Text("Sans dossier", bundle: .module)
                            }
                        }
                    }
                    Section {
                        ForEach(chips.entries) { entry in
                            row(.space(entry.space.id), identifier: entry.space.name, count: entry.openCount, depth: entry.depth) {
                                Text(entry.space.name)
                            }
                        }
                    } header: {
                        Text("Dossiers", bundle: .module)
                    }
                } else if matches.isEmpty {
                    ContentUnavailableView.search(text: trimmedQuery)
                } else {
                    // Une recherche liste à plat : on cherche un nom, pas une place dans l'arbre.
                    Section {
                        ForEach(matches) { entry in
                            row(.space(entry.space.id), identifier: entry.space.name, count: entry.openCount) {
                                Text(entry.space.name)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Chercher un dossier", bundle: .module))
            .navigationTitle(Text("Filtrer par dossier", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // La croix du système, comme dans les apps d'Apple (D133).
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier("tasks.picker.close")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matches: [TaskFolderChips.Entry] {
        chips.entries.filter { $0.space.name.localizedStandardContains(trimmedQuery) }
    }

    private func row(
        _ filter: TaskFolderFilter,
        identifier: String,
        count: Int,
        depth: Int = 0,
        label: () -> Text
    ) -> some View {
        Button {
            selection = filter
            dismiss()
        } label: {
            HStack {
                label()
                    .foregroundStyle(.primary)
                    .padding(.leading, CGFloat(depth) * 20)
                Spacer()
                Text("\(count)")
                    .foregroundStyle(.readableSecondary)
                    .monospacedDigit()
                if selection == filter {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selection == filter ? .isSelected : [])
        .accessibilityIdentifier("tasks.picker.\(identifier)")
    }
}
