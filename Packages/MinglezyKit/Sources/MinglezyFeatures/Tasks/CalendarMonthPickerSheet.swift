import MinglezyUI
import SwiftUI

/// Choisir un mois et une année d'un coup, sans passer par les flèches du calendrier (D69).
/// L'année se change avec ses deux flèches, puis un appui sur un mois y va et ferme la feuille.
struct CalendarMonthPickerSheet: View {
    /// Le mois affiché par le calendrier.
    let current: Date
    let onPick: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var year: Int
    /// La largeur de la grille des mois, pour savoir si leurs noms entiers y tiennent.
    @State private var gridWidth: CGFloat = 0

    private var calendar: Calendar { .current }

    init(current: Date, onPick: @escaping (Date) -> Void) {
        self.current = current
        self.onPick = onPick
        _year = State(initialValue: Calendar.current.component(.year, from: current))
    }

    var body: some View {
        // En très grand texte, deux colonnes et une feuille qui défile : les mois restent lisibles en entier (L4).
        ScrollView {
            content
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.large] : [.height(330)])
        .presentationDragIndicator(.visible)
    }

    private var content: some View {
        VStack(spacing: 8) {
            HStack {
                yearButton(-1, symbol: "chevron.left", label: Text("Année précédente", bundle: .module))
                Spacer()
                Text(String(year))
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("calendar.picker.year")
                Spacer()
                yearButton(1, symbol: "chevron.right", label: Text("Année suivante", bundle: .module))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: columnCount), spacing: 8) {
                ForEach(1...12, id: \.self) { month in monthCell(month) }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridWidth = $0 }
        }
        .padding(16)
        .padding(.top, 8)
    }

    /// Deux colonnes en très grand texte, trois sinon.
    private var columnCount: Int { dynamicTypeSize.isAccessibilitySize ? 2 : 3 }

    /// Vrai quand un nom de mois entier ne tient pas dans sa case (« septiembre » en très grand texte). Tous les mois
    /// prennent alors leur nom court : une grille qui mêle « janvier » et « sept. » paraît mal faite.
    private var usesShortNames: Bool {
        guard gridWidth > 0 else { return false }
        let columns = CGFloat(columnCount)
        // La largeur d'une case, moins la marge de 4 points de chaque côté du nom.
        let available = (gridWidth - 8 * (columns - 1)) / columns - 8
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        let size = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits).pointSize
        let font = UIFont.systemFont(ofSize: size, weight: .medium)
        return calendar.standaloneMonthSymbols.contains { ($0 as NSString).size(withAttributes: [.font: font]).width > available }
    }

    private func yearButton(_ delta: Int, symbol: String, label: Text) -> some View {
        Button {
            year += delta
        } label: {
            Image(systemName: symbol)
                .frame(minWidth: Metrics.minimumTapTarget, minHeight: Metrics.minimumTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .accessibilityLabel(label)
        .accessibilityIdentifier(delta < 0 ? "calendar.picker.year.previous" : "calendar.picker.year.next")
    }

    private func monthCell(_ month: Int) -> some View {
        let isCurrent = year == calendar.component(.year, from: current) && month == calendar.component(.month, from: current)
        let name = calendar.standaloneMonthSymbols[month - 1]
        let shortName = calendar.shortStandaloneMonthSymbols[month - 1]
        return Button {
            guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return }
            onPick(first)
            dismiss()
        } label: {
            // Le nom entier quand tous tiennent, sinon le nom court du système (« sept. », « nov. »), jamais un nom coupé.
            Text(usesShortNames ? shortName : name)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .font(.body.weight(.medium))
                .padding(.horizontal, 4)
                .foregroundStyle(isCurrent ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: Metrics.minimumTapTarget)
                .background(isCurrent ? Color.accentColor : Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(name))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("calendar.picker.month.\(month)")
    }
}
