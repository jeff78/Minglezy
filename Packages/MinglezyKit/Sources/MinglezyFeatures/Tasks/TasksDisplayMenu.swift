import SwiftUI

/// Le haut du menu « … » de l'onglet Tâches : choisir des tâches, la liste ou le calendrier, et la façon de les afficher.
///
/// Ces choix étaient dans les réglages (D103, D105 et D106). Ils sont maintenant là où l'on regarde les tâches, comme
/// « Afficher en galerie » dans Notes (D132).
struct TasksDisplayMenu: View {
    @Binding var showsCalendar: Bool
    let onSelect: () -> Void

    @AppStorage(TaskRowDensity.key) private var density = TaskRowDensity.standard
    @AppStorage(CalendarStyle.key) private var style = CalendarStyle.standard
    @AppStorage(CalendarTaskDisplay.key) private var display = CalendarTaskDisplay.standard

    var body: some View {
        Button(action: onSelect) {
            Label {
                Text("Sélectionner", bundle: .module)
            } icon: {
                Image(systemName: "checkmark.circle")
            }
        }
        .accessibilityIdentifier("tasks.select")

        Picker(selection: $showsCalendar) {
            Label {
                Text("Liste", bundle: .module)
            } icon: {
                Image(systemName: "list.bullet")
            }
            .tag(false)
            .accessibilityIdentifier("tasks.viewMode.list")
            Label {
                Text("Calendrier", bundle: .module)
            } icon: {
                Image(systemName: "calendar")
            }
            .tag(true)
            .accessibilityIdentifier("tasks.viewMode.calendar")
        } label: {
            Text("Afficher en", bundle: .module)
        }
        .pickerStyle(.inline)

        Menu {
            Picker(selection: $density) {
                Text("Compactes", bundle: .module).tag(TaskRowDensity.compact)
                Text("Confortables", bundle: .module).tag(TaskRowDensity.comfortable)
            } label: {
                Text("Lignes", bundle: .module)
            }
            .pickerStyle(.inline)
            .accessibilityIdentifier("tasks.density")
            if showsCalendar {
                Picker(selection: $style) {
                    Text("Mois", bundle: .module).tag(CalendarStyle.month)
                    Text("Semaine puis mois", bundle: .module).tag(CalendarStyle.weekThenMonth)
                } label: {
                    Text("Calendrier", bundle: .module)
                }
                .pickerStyle(.inline)
                .accessibilityIdentifier("tasks.calendarStyle")
                Picker(selection: $display) {
                    Text("Titres dans les jours", bundle: .module).tag(CalendarTaskDisplay.titles)
                    Text("Points dans les jours", bundle: .module).tag(CalendarTaskDisplay.dots)
                } label: {
                    Text("Tâches", bundle: .module)
                }
                .pickerStyle(.inline)
                .accessibilityIdentifier("tasks.calendarTasks")
            }
        } label: {
            Label {
                Text("Présentation", bundle: .module)
            } icon: {
                Image(systemName: "slider.horizontal.3")
            }
        }
        .accessibilityIdentifier("tasks.presentation")
    }
}
