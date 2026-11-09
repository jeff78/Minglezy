import MinglezyCore
import SwiftUI

/// L'heure et la durée d'une tâche (D128), sous l'échéance. Donner une heure à une tâche qui n'en a pas est réservé à Minglezy
/// Plus. Une tâche qui a déjà une heure garde la sienne et peut la modifier ou la retirer sans abonnement.
struct TaskTimeBlockSection: View {
    @Bindable var model: TaskEditorModel
    let plusGate: PlusGate
    let services: AppServices

    var body: some View {
        if model.dueDate != nil {
            Toggle(
                isOn: Binding(
                    get: { model.startMinute != nil },
                    set: { enabled in
                        if enabled {
                            plusGate.perform(.timeBlocks, entitlements: services.entitlements) { model.setTimeBlockEnabled(true) }
                        } else {
                            model.setTimeBlockEnabled(false)
                        }
                    })
            ) {
                HStack {
                    Text("Heure", bundle: .module)
                    if model.startMinute == nil && !plusGate.allows(.timeBlocks) { PlusBadge() }
                }
            }
            .accessibilityIdentifier("task.time")

            if model.startMinute != nil {
                DatePicker(
                    selection: Binding(get: { model.startDate() ?? .now }, set: { model.setStartTime($0) }),
                    displayedComponents: .hourAndMinute
                ) {
                    Text("Début", bundle: .module)
                }
                .accessibilityIdentifier("task.time.start")

                Picker(selection: $model.durationMinutes) {
                    Text("Aucune", bundle: .module).tag(Int?.none)
                    ForEach(durationChoices, id: \.self) { minutes in
                        Text(Self.durationText(minutes)).tag(Int?.some(minutes))
                    }
                } label: {
                    Text("Durée", bundle: .module)
                }
                .accessibilityIdentifier("task.time.duration")

                Menu {
                    ForEach(ReminderOffset.allCases) { offset in
                        Button {
                            plusGate.perform(.timeBlocks, entitlements: services.entitlements) {
                                Task { await model.addReminder(before: offset) }
                            }
                        } label: {
                            Self.offsetText(offset)
                        }
                        .disabled(model.reminderDate(before: offset) == nil || model.reminderCount >= TaskItem.maximumReminders)
                        .accessibilityIdentifier("task.time.before.\(offset.rawValue)")
                    }
                } label: {
                    Label {
                        Text("Ajouter un rappel avant", bundle: .module)
                    } icon: {
                        Image(systemName: "bell.badge")
                    }
                }
                .accessibilityIdentifier("task.time.before")
            }
        }
    }

    /// Les durées proposées, avec celle de la tâche si elle n'y est pas (par exemple venue d'un autre appareil).
    private var durationChoices: [Int] {
        var choices = TaskItem.durationChoices
        if let current = model.durationMinutes, !choices.contains(current) {
            choices.append(current)
            choices.sort()
        }
        return choices
    }

    static func durationText(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private static func offsetText(_ offset: ReminderOffset) -> Text {
        switch offset {
        case .atStart: Text("À l'heure du début", bundle: .module)
        case .tenMinutes: Text("10 minutes avant", bundle: .module)
        case .oneHour: Text("1 heure avant", bundle: .module)
        case .oneDay: Text("1 jour avant", bundle: .module)
        }
    }
}
