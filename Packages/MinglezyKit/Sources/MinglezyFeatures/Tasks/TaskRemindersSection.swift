import MinglezyCore
import MinglezyUI
import SwiftUI

/// Une pastille « Plus » à côté d'une action réservée à l'abonnement (D128). Elle disparaît pour un abonné.
struct PlusBadge: View {
    var body: some View {
        Text("Plus", bundle: .module)
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .foregroundStyle(Color.accentColor)
            .background(Color.accentColor.opacity(0.14), in: Capsule())
            .accessibilityHidden(true)
    }
}

/// Les rappels d'une tâche (D128) : le premier est libre, les suivants, jusqu'à cinq, sont réservés à Minglezy Plus.
struct TaskRemindersSection: View {
    @Bindable var model: TaskEditorModel
    let plusGate: PlusGate
    let services: AppServices

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { model.reminderDate != nil }, set: { setReminder($0) })) {
                Text("Rappel", bundle: .module)
            }
            if model.reminderDate != nil {
                DatePicker(
                    selection: Binding(get: { model.reminderDate ?? .now }, set: { model.reminderDate = $0 }),
                    displayedComponents: [.date, .hourAndMinute]
                ) {
                    Text("Quand", bundle: .module)
                }
                ForEach(Array(model.extraReminders.enumerated()), id: \.offset) { index, date in
                    HStack {
                        DatePicker(
                            selection: Binding(
                                get: { model.extraReminders.indices.contains(index) ? model.extraReminders[index] : date },
                                set: { model.setExtraReminder(at: index, to: $0) }
                            ),
                            displayedComponents: [.date, .hourAndMinute]
                        ) {
                            Text("Rappel \(index + 2)", bundle: .module)
                        }
                        .accessibilityIdentifier("task.reminder.extra.\(index)")
                        Button(role: .destructive) {
                            model.removeExtraReminder(at: index)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .frame(minWidth: Metrics.minimumTapTarget, minHeight: Metrics.minimumTapTarget)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.red)
                        .accessibilityLabel(Text("Retirer le rappel", bundle: .module))
                        .accessibilityIdentifier("task.reminder.remove.\(index)")
                    }
                }
                if model.canAddReminder {
                    Button {
                        // Le premier rappel est libre. Tous les suivants demandent Plus ; un rappel déjà posé reste libre.
                        plusGate.perform(.extraReminders, entitlements: services.entitlements) { model.addReminder() }
                    } label: {
                        HStack {
                            Label {
                                Text("Ajouter un rappel", bundle: .module)
                            } icon: {
                                Image(systemName: "plus.circle")
                            }
                            if !plusGate.allows(.extraReminders) { PlusBadge() }
                        }
                    }
                    .accessibilityIdentifier("task.reminder.add")
                }
            }
        }
    }

    private func setReminder(_ enabled: Bool) {
        Task { await model.setReminderEnabled(enabled) }
    }
}
