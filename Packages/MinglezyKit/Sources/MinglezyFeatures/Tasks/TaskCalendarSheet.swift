import MinglezyCore
import SwiftUI

/// Les trois hauteurs de la feuille qui porte la liste du jour dans le style « Feuille » (D103).
enum SheetDetent: CaseIterable {
    /// Seulement l'entête : le mois est entièrement visible, pour y déposer une tâche.
    case peek
    case half
    /// Presque tout l'écran : toute la liste, la grille réduite à son titre.
    case large

    var next: SheetDetent {
        switch self {
        case .peek: .half
        case .half: .large
        case .large: .peek
        }
    }
}

/// Le style « Feuille » : le mois en grande grille avec les titres des tâches, et la liste du jour dans une feuille qu'on monte
/// ou qu'on descend, comme dans Plans (D103).
///
/// La feuille est un panneau de la vue et non une feuille du système : elle doit rester au-dessus de la barre d'onglets, sans
/// bloquer le reste de l'écran, et ne pas se fermer.
extension TaskCalendarView {
    /// La hauteur d'une case : plus haute avec les titres du style « Feuille », plus basse avec les points des autres styles.
    var cellHeight: CGFloat { style == .sheet ? 60 : 44 }

    func sheetLayout(shownDays: [Date], open: [TaskItem], done: [TaskItem], isEmpty: Bool) -> some View {
        GeometryReader { geometry in
            let full = geometry.size.height
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    monthCard(shownDays)
                    Spacer(minLength: 0)
                }
                VStack(spacing: 0) {
                    sheetHandle(full: full)
                    dayList(open: open, done: done, isEmpty: isEmpty, showsDayTitle: false)
                        // Le défilement de la liste commande la feuille : la faire défiler vers le haut la monte, la tirer vers le bas
                        // depuis son début la descend. La liste rebondit même courte, pour que le geste soit toujours reçu.
                        .scrollBounceBehavior(.always)
                        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { _, offset in
                            followList(offset: offset)
                        }
                        .scrollContentBackground(.hidden)
                        // L'entête de la feuille porte déjà le jour : la liste commence juste dessous.
                        .contentMargins(.top, 0, for: .scrollContent)
                        .environment(\.defaultMinListHeaderHeight, 0)
                }
                .frame(height: sheetHeight(in: full), alignment: .top)
                .frame(maxWidth: .infinity)
                .background(Color(.systemGroupedBackground), in: Self.sheetShape)
                // Sans rognage, la liste déborde de la feuille quand celle-ci est basse.
                .clipShape(Self.sheetShape)
                .shadow(color: .black.opacity(0.14), radius: 12, y: -4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    private static let sheetShape = UnevenRoundedRectangle(topLeadingRadius: 26, topTrailingRadius: 26)

    /// La place prise en bas par la barre d'onglets, sous laquelle la feuille continue : son entête doit rester au-dessus.
    private static let tabBarClearance: CGFloat = 90

    private func detentHeight(_ detent: SheetDetent, in full: CGFloat) -> CGFloat {
        switch detent {
        case .peek: 64 + Self.tabBarClearance
        case .half: max(300, full * 0.5)
        case .large: max(300, full - 96)
        }
    }

    /// La feuille suit le défilement de la liste. `offset` est la distance dont la liste est remontée : positive quand on la fait
    /// défiler vers le haut, négative quand on la tire vers le bas depuis son début. Une marge évite de réagir à un simple frôlement.
    private func followList(offset: CGFloat) {
        if offset > 6, sheetDetent != .large, !keyboardIsUp {
            withAnimation(.snappy) { sheetDetent = .large }
        } else if offset < -40, sheetDetent == .large, !keyboardIsUp {
            withAnimation(.snappy) { sheetDetent = .half }
        }
    }

    /// Arrime la feuille à la hauteur la plus proche de celle où le geste la mènerait.
    private func settleSheet(predictedTranslation: CGFloat, full: CGFloat) {
        let projected = detentHeight(sheetDetent, in: full) - predictedTranslation
        let target = SheetDetent.allCases.min {
            abs(detentHeight($0, in: full) - projected) < abs(detentHeight($1, in: full) - projected)
        }
        withAnimation(.snappy) {
            sheetDetent = target ?? sheetDetent
            sheetDrag = 0
        }
    }

    /// Le clavier ouvert, par exemple pour la saisie rapide, monte la feuille : sinon la ligne d'ajout serait cachée.
    private func sheetHeight(in full: CGFloat) -> CGFloat {
        let base = detentHeight(keyboardIsUp ? .large : sheetDetent, in: full)
        return min(max(base - sheetDrag, detentHeight(.peek, in: full)), detentHeight(.large, in: full))
    }

    /// L'entête de la feuille : la poignée et le jour. Un toucher la monte d'un cran, un glissement la place où l'on veut.
    private func sheetHandle(full: CGFloat) -> some View {
        VStack(spacing: 4) {
            Capsule().fill(Color(.systemGray3)).frame(width: 36, height: 5)
            Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(Self.dateFont)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
        }
        .padding(.top, 8)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.snappy) { sheetDetent = sheetDetent.next } }
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { sheetDrag = $0.translation.height }
                .onEnded { settleSheet(predictedTranslation: $0.predictedEndTranslation.height, full: full) }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide))))
        .accessibilityValue(detentName)
        .accessibilityHint(Text("Touche deux fois pour monter ou descendre la liste", bundle: .module))
        .accessibilityAddTraits(.isButton)
        .accessibilityAdjustableAction { direction in
            let all = SheetDetent.allCases
            guard let index = all.firstIndex(of: sheetDetent) else { return }
            let target = direction == .increment ? index + 1 : index - 1
            if all.indices.contains(target) { withAnimation(.snappy) { sheetDetent = all[target] } }
        }
        .accessibilityIdentifier("calendar.sheet.handle")
    }

    private var detentName: Text {
        switch sheetDetent {
        case .peek: Text("Réduite", bundle: .module)
        case .half: Text("Moyenne", bundle: .module)
        case .large: Text("Haute", bundle: .module)
        }
    }
}
