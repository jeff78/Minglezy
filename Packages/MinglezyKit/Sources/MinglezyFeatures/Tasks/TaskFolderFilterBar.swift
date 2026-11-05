import MinglezyCore
import MinglezyUI
import SwiftUI

/// La rangée de puces au-dessus des tâches : toutes, un dossier, ou celles qui ne sont rangées nulle part.
///
/// « Toutes » reste fixée à gauche, séparée des dossiers qui défilent, et « n autres » fixée à droite : avec des dizaines
/// de dossiers, ni l'une ni l'autre ne doit se perdre au bout de la rangée. Les bords de la zone qui défile sont estompés
/// pour montrer qu'il y a une suite, et le choix en cours est recentré quand il change (D67, D68).
struct TaskFolderFilterBar: View {
    let chips: TaskFolderChips
    @Binding var selection: TaskFolderFilter
    @State private var showsPicker = false

    /// La hauteur visible d'une puce. La zone tactile fait quand même 44 points.
    private static let chipHeight: CGFloat = 30
    private static let fade: CGFloat = 14

    var body: some View {
        HStack(spacing: 0) {
            chip(.all, identifier: "all") { Text("Toutes", bundle: .module) }
                .padding(.leading, 16)
            Rectangle()
                .fill(Color.secondary.opacity(0.35))
                .frame(width: 1, height: 18)
                .padding(.horizontal, 6)
                .accessibilityHidden(true)
            scrollingChips
                .padding(.trailing, chips.overflow > 0 ? 0 : 8)
            if chips.overflow > 0 {
                moreChip
                    .padding(.trailing, 16)
            }
        }
        // Sans `.contain`, l'identifiant du conteneur remplacerait celui de chaque puce.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.filters")
        .sheet(isPresented: $showsPicker) {
            TaskFolderPickerSheet(chips: chips, selection: $selection)
        }
    }

    private var scrollingChips: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(chips.folders) { space in
                        chip(.space(space.id), identifier: space.name) { Text(space.name) }
                            .id(TaskFolderFilter.space(space.id))
                    }
                    if chips.hasUnfiled {
                        chip(.unfiled, identifier: "unfiled") { Text("Sans dossier", bundle: .module) }
                            .id(TaskFolderFilter.unfiled)
                    }
                }
                // Au repos, les puces ne sont pas dans les bords estompés.
                .padding(.horizontal, Self.fade)
            }
            .mask(edgeFade)
            .onChange(of: selection) { _, chosen in
                withAnimation { proxy.scrollTo(chosen, anchor: .center) }
            }
        }
    }

    private var edgeFade: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fade)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: Self.fade)
        }
    }

    /// Ouvre la liste de tous les dossiers. Contour seul : elle ne reste jamais « choisie ».
    private var moreChip: some View {
        Button {
            showsPicker = true
        } label: {
            Label {
                Text("\(chips.overflow) autres", bundle: .module)
            } icon: {
                Image(systemName: "magnifyingglass")
            }
            .font(.footnote.weight(.medium))
            .lineLimit(1)
            .foregroundStyle(Color.accentColor)
            .padding(.horizontal, 12)
            .frame(height: Self.chipHeight)
            .overlay(Capsule().strokeBorder(Color.accentColor.opacity(0.6)))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(minHeight: Metrics.minimumTapTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Voir tous les dossiers, \(chips.overflow) de plus", bundle: .module))
        .accessibilityIdentifier("tasks.filter.more")
    }

    private func chip(_ filter: TaskFolderFilter, identifier: String, label: () -> Text) -> some View {
        let isSelected = selection == filter
        return Button {
            selection = filter
        } label: {
            label()
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .frame(height: Self.chipHeight)
                .background(isSelected ? Color.accentColor : Color(.secondarySystemFill), in: Capsule())
                // Le texte grandit avec les réglages de l'iPhone, mais pas au point de faire déborder la rangée.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                // La puce est plus basse que la zone tactile, qui reste d'au moins 44 points.
                .frame(minHeight: Metrics.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tasks.filter.\(identifier)")
    }
}
