import MinglezyCore
import MinglezyUI
import SwiftUI

/// La répétition personnalisée d'une tâche (D145), comme « Personnaliser » dans Rappels : un rythme, un intervalle, les
/// jours de la semaine ou le jour du mois, et une fin. La feuille s'ouvre depuis le choix « Personnalisée » de l'éditeur,
/// réservé à Minglezy Plus. Rien n'est enregistré avant la coche.
struct CustomRecurrenceSheet: View {
    private enum EndKind: Hashable {
        case never, date, count
    }

    let dueDate: Date
    let onSave: (Recurrence, RecurrenceRule?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var frequency: Recurrence
    @State private var interval: Int
    @State private var weekdays: Set<Int>
    @State private var byWeekday: Bool
    @State private var endKind: EndKind
    @State private var endDate: Date
    @State private var count: Int

    private var calendar: Calendar { .current }

    init(recurrence: Recurrence?, rule: RecurrenceRule?, dueDate: Date, onSave: @escaping (Recurrence, RecurrenceRule?) -> Void) {
        self.dueDate = dueDate
        self.onSave = onSave
        let frequency = recurrence ?? .weekly
        _frequency = State(initialValue: frequency)
        _interval = State(initialValue: rule?.interval ?? 1)
        let dueWeekday = Calendar.current.component(.weekday, from: dueDate)
        _weekdays = State(initialValue: rule?.weekdays.isEmpty == false ? rule?.weekdays ?? [dueWeekday] : [dueWeekday])
        _byWeekday = State(initialValue: rule?.monthlyWeekday != nil)
        switch rule?.end {
        case .onDate(let date):
            _endKind = State(initialValue: .date)
            _endDate = State(initialValue: date)
            _count = State(initialValue: 5)
        case .afterCount(let remaining):
            _endKind = State(initialValue: .count)
            _endDate = State(initialValue: Self.defaultEnd(after: dueDate))
            _count = State(initialValue: remaining)
        case nil:
            _endKind = State(initialValue: .never)
            _endDate = State(initialValue: Self.defaultEnd(after: dueDate))
            _count = State(initialValue: 5)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $frequency) {
                        Text("Chaque jour", bundle: .module).tag(Recurrence.daily)
                        Text("Chaque semaine", bundle: .module).tag(Recurrence.weekly)
                        Text("Chaque mois", bundle: .module).tag(Recurrence.monthly)
                        Text("Chaque année", bundle: .module).tag(Recurrence.yearly)
                    } label: {
                        Text("Fréquence", bundle: .module)
                    }
                    .accessibilityIdentifier("recurrence.frequency")
                    Stepper(value: $interval, in: 1...RecurrenceRule.maximumInterval) {
                        Text(RecurrenceText.capitalized(RecurrenceText.interval(frequency, every: interval)))
                    }
                    .accessibilityIdentifier("recurrence.interval")
                }

                if frequency == .weekly {
                    Section {
                        ForEach(orderedWeekdays, id: \.self) { weekday in weekdayRow(weekday) }
                    } header: {
                        Text("Les jours", bundle: .module)
                    }
                }

                if frequency == .monthly {
                    Section {
                        Picker(selection: $byWeekday) {
                            Text(RecurrenceText.capitalized(RecurrenceText.dayOfMonth(dueDate))).tag(false)
                            Text(RecurrenceText.capitalized(RecurrenceText.ordinal(.init(of: dueDate, calendar: calendar))))
                                .tag(true)
                        } label: {
                            Text("Dans le mois", bundle: .module)
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                        .accessibilityIdentifier("recurrence.monthly")
                    } header: {
                        Text("Dans le mois", bundle: .module)
                    }
                }

                Section {
                    Picker(selection: $endKind) {
                        Text("Jamais", bundle: .module).tag(EndKind.never)
                        Text("À une date", bundle: .module).tag(EndKind.date)
                        Text("Après un nombre de fois", bundle: .module).tag(EndKind.count)
                    } label: {
                        Text("Fin", bundle: .module)
                    }
                    .accessibilityIdentifier("recurrence.end")
                    if endKind == .date {
                        DatePicker(selection: $endDate, in: dueDate..., displayedComponents: .date) {
                            Text("Date de fin", bundle: .module)
                        }
                        .accessibilityIdentifier("recurrence.endDate")
                    }
                    if endKind == .count {
                        Stepper(value: $count, in: 1...RecurrenceRule.maximumCount) {
                            Text("\(count) fois", bundle: .module)
                        }
                        .accessibilityIdentifier("recurrence.count")
                    }
                } footer: {
                    // Le résumé dit ce qui sera enregistré, dans les mots de la ligne de l'éditeur.
                    Text(RecurrenceText.capitalized(RecurrenceText.summary(frequency, rule: rule)))
                        .accessibilityIdentifier("recurrence.summary")
                }
            }
            .navigationTitle(Text("Répétition personnalisée", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) {
                        dismiss()
                    }
                    .accessibilityIdentifier("recurrence.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        onSave(frequency, rule)
                        dismiss()
                    }
                    .accessibilityIdentifier("recurrence.done")
                }
            }
        }
    }

    /// La règle des choix de la feuille, `nil` s'ils reviennent à une répétition simple.
    private var rule: RecurrenceRule? {
        var rule = RecurrenceRule(interval: interval)
        // Le seul jour de l'échéance revient à « chaque semaine » : il n'y a rien à préciser.
        let dueWeekday = calendar.component(.weekday, from: dueDate)
        if frequency == .weekly, weekdays != [dueWeekday] { rule.weekdays = weekdays }
        if frequency == .monthly, byWeekday { rule.monthlyWeekday = .init(of: dueDate, calendar: calendar) }
        switch endKind {
        case .never: rule.end = nil
        case .date: rule.end = .onDate(calendar.startOfDay(for: endDate))
        case .count: rule.end = .afterCount(count)
        }
        return rule.normalized(for: frequency)
    }

    /// Les jours dans l'ordre de la semaine de la région, lundi en tête en France.
    private var orderedWeekdays: [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    private func weekdayRow(_ weekday: Int) -> some View {
        let isOn = weekdays.contains(weekday)
        return Button {
            // Il reste toujours au moins un jour.
            if isOn, weekdays.count > 1 {
                weekdays.remove(weekday)
            } else {
                weekdays.insert(weekday)
            }
        } label: {
            HStack {
                Text(RecurrenceText.capitalized(calendar.standaloneWeekdaySymbols[weekday - 1]))
                    .foregroundStyle(.primary)
                Spacer()
                if isOn {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        // Le nom du jour s'écrit comme un texte, pas comme un lien : seule la coche prend la couleur d'accent.
        .tint(.primary)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("recurrence.weekday.\(weekday)")
    }

    /// Une fin proposée trois mois après l'échéance, pour ne pas partir d'une date déjà passée.
    private static func defaultEnd(after due: Date) -> Date {
        Calendar.current.date(byAdding: .month, value: 3, to: due) ?? due
    }
}
