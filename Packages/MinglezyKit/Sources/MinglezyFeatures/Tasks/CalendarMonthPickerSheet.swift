import MinglezyUI
import SwiftUI

/// Choisir un mois et une année d'un coup, sans passer par les flèches du calendrier (D69).
/// L'année se change avec ses deux flèches, puis un appui sur un mois y va et ferme la feuille.
struct CalendarMonthPickerSheet: View {
    /// Le mois affiché par le calendrier.
    let current: Date
    let onPick: (Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var year: Int

    private var calendar: Calendar { .current }

    init(current: Date, onPick: @escaping (Date) -> Void) {
        self.current = current
        self.onPick = onPick
        _year = State(initialValue: Calendar.current.component(.year, from: current))
    }

    var body: some View {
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
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(1...12, id: \.self) { month in monthCell(month) }
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .presentationDetents([.height(330)])
        .presentationDragIndicator(.visible)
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
        return Button {
            guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return }
            onPick(first)
            dismiss()
        } label: {
            Text(name)
                .font(.body.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isCurrent ? Color.white : Color.primary)
                .frame(maxWidth: .infinity, minHeight: Metrics.minimumTapTarget)
                .background(isCurrent ? Color.accentColor : Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("calendar.picker.month.\(month)")
    }
}
