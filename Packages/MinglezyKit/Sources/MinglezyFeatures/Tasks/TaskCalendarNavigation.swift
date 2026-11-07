import MinglezyCore
import SwiftUI

/// Changer de semaine, de mois ou de jour dans le calendrier (D103).
extension TaskCalendarView {
    /// Un balayage horizontal change de semaine ou de mois. Sauf avec la feuille, un balayage vertical sur la grille ouvre
    /// ou ferme le mois.
    var monthSwipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                if abs(value.translation.width) > abs(value.translation.height) * 2 {
                    shift(by: value.translation.width < 0 ? 1 : -1)
                } else if style != .sheet, abs(value.translation.height) > abs(value.translation.width) * 2 {
                    withAnimation(.snappy) { monthExpanded = value.translation.height > 0 }
                }
            }
    }

    /// Vrai quand la grille montre le mois entier au repos. Le style « Feuille » le montre toujours.
    var showsMonth: Bool { (style == .sheet || monthExpanded) && !keyboardIsUp }

    /// Où en est la grille : 0 le mois entier, 1 la semaine, entre les deux pendant que le doigt la replie ou l'ouvre (D104).
    /// Le clavier ouvert la replie sur la semaine, et le style « Feuille » ne se replie jamais.
    var foldProgress: CGFloat {
        if style == .sheet { return 0 }
        if keyboardIsUp { return 1 }
        return liveFold ?? (monthExpanded ? 0 : 1)
    }

    /// La ligne de la grille qui contient le jour touché.
    func week(in days: [Date]) -> [Date] {
        guard let index = days.firstIndex(of: selectedDay) else { return Array(days.prefix(7)) }
        let start = index / 7 * 7
        return Array(days[start..<min(start + 7, days.count)])
    }

    /// Passe à la semaine ou au mois voisin, selon ce que la grille montre.
    func shift(by delta: Int) {
        if showsMonth {
            shiftMonth(by: delta)
        } else if let target = calendar.date(byAdding: .day, value: 7 * delta, to: selectedDay) {
            selectedDay = calendar.startOfDay(for: target)
        }
    }

    /// Le bouton qui ouvre le mois sous la semaine, et le referme (D103).
    var expandButton: some View {
        Button {
            withAnimation(.snappy) { monthExpanded.toggle() }
        } label: {
            HStack(spacing: 4) {
                if monthExpanded { Text("Semaine", bundle: .module) } else { Text("Mois", bundle: .module) }
                Image(systemName: monthExpanded ? "chevron.up" : "chevron.down")
                    .font(.caption.weight(.bold))
                    .accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.accentColor)
            .frame(maxWidth: .infinity, minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(monthExpanded ? Text("Afficher la semaine", bundle: .module) : Text("Afficher le mois", bundle: .module))
        .accessibilityIdentifier("calendar.expand")
    }

    /// Passe au mois voisin et choisit le jour affiché : aujourd'hui s'il est dans ce mois, sinon le premier.
    func shiftMonth(by delta: Int) {
        guard let target = calendar.date(byAdding: .month, value: delta, to: selectedDay) else { return }
        goTo(month: target)
    }

    /// Affiche le mois de `target`, avec la même règle que les flèches pour le jour choisi.
    func goTo(month target: Date) {
        if calendar.isDate(target, equalTo: .now, toGranularity: .month) {
            selectedDay = calendar.startOfDay(for: .now)
        } else {
            selectedDay = calendar.dateInterval(of: .month, for: target)?.start ?? calendar.startOfDay(for: target)
        }
    }
}
