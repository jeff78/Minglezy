import MinglezyCore
import MinglezyUI
import SwiftUI

/// Feuille qui propose les espaces où ranger une note ou une tâche : un choix et c'est fait.
struct SpacePickerSheet: View {
    let services: AppServices
    let currentSpaceId: UUID?
    let onSelect: (UUID?) -> Void

    @State private var model = SpaceOverviewModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Button {
                    choose(nil)
                } label: {
                    row(icon: "tray", name: Text("Sans espace", bundle: .module), depth: 0, isSelected: currentSpaceId == nil)
                }
                .accessibilityIdentifier("space.choice.none")

                ForEach(model.overview.tree.flattened, id: \.space.id) { entry in
                    Button {
                        choose(entry.space.id)
                    } label: {
                        row(
                            icon: entry.space.symbolName,
                            name: Text(entry.space.name),
                            depth: entry.depth,
                            isSelected: currentSpaceId == entry.space.id
                        )
                    }
                }

                if model.hasLoaded, model.overview.tree.roots.isEmpty {
                    Text("Crée un dossier ou un projet dans l'onglet Espaces pour y ranger tes notes et tes tâches.", bundle: .module)
                        .font(.footnote)
                        .foregroundStyle(.readableSecondary)
                }
            }
            .navigationTitle(Text("Ranger dans", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Annuler", bundle: .module)
                    }
                }
            }
            .task { await model.observe(services.spaces) }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(icon: String, name: Text, depth: Int, isSelected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(.tint)
                .frame(width: 24)
            name
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
            }
        }
        .padding(.leading, depth == 0 ? 0 : 28)
        .contentShape(Rectangle())
    }

    private func choose(_ spaceId: UUID?) {
        onSelect(spaceId)
        dismiss()
    }
}
