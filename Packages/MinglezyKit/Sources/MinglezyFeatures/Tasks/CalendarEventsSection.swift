import MinglezyCore
import Observation
import SwiftUI

/// Les événements du Calendrier d'Apple pour le jour touché dans l'agenda des tâches (D128). Ils sont en lecture seule et libres,
/// sans abonnement. L'accès n'est demandé que quand l'utilisateur touche « Afficher mes événements », jamais au lancement.
@MainActor
@Observable
final class DayEventsModel {
    private(set) var access: CalendarAccess = .denied
    private(set) var events: [CalendarEvent] = []

    func load(day: Date, provider: any CalendarEventsProviding, calendar: Calendar = .current) {
        access = provider.access()
        guard access == .allowed, let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: day)) else {
            events = []
            return
        }
        events = provider.events(from: calendar.startOfDay(for: day), to: end)
    }

    /// Demande l'accès au Calendrier, puis relit les événements du jour.
    func requestAccess(day: Date, provider: any CalendarEventsProviding, calendar: Calendar = .current) async {
        _ = await provider.requestAccess()
        load(day: day, provider: provider, calendar: calendar)
    }
}

/// La section « Calendrier » en tête de la liste du jour : les événements, ou la proposition de les afficher.
struct CalendarEventsSection: View {
    let model: DayEventsModel
    let onRequestAccess: () -> Void

    var body: some View {
        if model.access == .notDetermined {
            Section {
                Button(action: onRequestAccess) {
                    Label {
                        Text("Afficher mes événements", bundle: .module)
                    } icon: {
                        Image(systemName: "calendar.badge.clock")
                    }
                }
                .accessibilityIdentifier("calendar.events.show")
            } footer: {
                Text("Minglezy lit ton Calendrier pour les montrer avec tes tâches. Il n'en modifie aucun.", bundle: .module)
            }
        } else if !model.events.isEmpty {
            Section {
                ForEach(model.events) { event in
                    HStack(spacing: 12) {
                        Text(timeText(event))
                            .font(.subheadline)
                            .monospacedDigit()
                            .foregroundStyle(.readableSecondary)
                            .frame(minWidth: 64, alignment: .leading)
                        Text(event.title.isEmpty ? String(localized: "Sans titre", bundle: .module) : event.title)
                            .lineLimit(2)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("calendar.event.\(event.id)")
                }
            } header: {
                Text("Calendrier", bundle: .module)
            }
        }
    }

    private func timeText(_ event: CalendarEvent) -> String {
        event.isAllDay
            ? String(localized: "Toute la journée", bundle: .module)
            : event.start.formatted(date: .omitted, time: .shortened)
    }
}
