import MinglezyCore
import SwiftUI

/// L'activité d'une note ou d'un dossier partagé : qui a fait quoi, et quand (décision D113, jalon 4).
struct ShareActivityView: View {
    let itemId: UUID
    let services: AppServices
    @State private var entries: [ShareActivity] = []
    @State private var isMuted = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: Binding(get: { !isMuted }, set: { setNotifications($0) })) {
                        Text("Me prévenir des changements", bundle: .module)
                    }
                    .accessibilityIdentifier("activity.notifications")
                } footer: {
                    Text("Tu es prévenu quand quelqu'un modifie ce qui est partagé avec toi. La notification peut arriver avec un peu de retard.", bundle: .module)
                }
                if entries.isEmpty {
                    Section {
                        Text("Rien pour l'instant. Ce que les autres feront ici apparaîtra dans cette liste.", bundle: .module)
                            .foregroundStyle(.readableSecondary)
                            .accessibilityIdentifier("activity.empty")
                    }
                } else {
                    Section {
                        ForEach(entries) { entry in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.sentence)
                                Text(entry.at, format: .relative(presentation: .named))
                                    .font(.caption)
                                    .foregroundStyle(.readableSecondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } header: {
                        Text("Activité", bundle: .module)
                    }
                }
            }
            .navigationTitle(Text("Activité", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // La croix du système, comme dans les apps d'Apple (D133).
                    Button(role: .close) {
                        dismiss()
                    }
                    .accessibilityIdentifier("share.activity.close")
                }
            }
        }
        .task {
            do {
                for try await list in services.activity.observe(itemId: itemId) { entries = list }
            } catch {}
        }
        .task {
            do {
                for try await muted in services.activity.observeMuted(itemId) { isMuted = muted }
            } catch {}
        }
    }

    private func setNotifications(_ enabled: Bool) {
        Task {
            try? await services.activity.setMuted(!enabled, itemId: itemId)
            // La permission du système se demande au premier besoin, jamais au lancement (décision D16).
            if enabled { _ = await services.reminders.requestPermission() }
        }
    }
}
