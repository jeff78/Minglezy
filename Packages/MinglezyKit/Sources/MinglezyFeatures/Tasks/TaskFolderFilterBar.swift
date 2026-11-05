import MinglezyCore
import MinglezyUI
import SwiftUI

/// La rangée de puces au-dessus des tâches : toutes, un espace, ou celles qui ne sont rangées nulle part.
struct TaskFolderFilterBar: View {
    let chips: TaskFolderChips
    @Binding var selection: TaskFolderFilter

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(.all, identifier: "all") { Text("Toutes", bundle: .module) }
                ForEach(chips.folders) { space in
                    chip(.space(space.id), identifier: space.name) { Text(space.name) }
                }
                if chips.hasUnfiled {
                    chip(.unfiled, identifier: "unfiled") { Text("Sans dossier", bundle: .module) }
                }
            }
            .padding(.horizontal, 16)
        }
        .accessibilityIdentifier("tasks.filters")
    }

    private func chip(_ filter: TaskFolderFilter, identifier: String, label: () -> Text) -> some View {
        let isSelected = selection == filter
        return Button {
            selection = filter
        } label: {
            label()
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(isSelected ? Color.accentColor : Color(.secondarySystemFill), in: Capsule())
                // La puce est plus basse que la zone tactile, qui reste d'au moins 44 points.
                .frame(minHeight: Metrics.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tasks.filter.\(identifier)")
    }
}
