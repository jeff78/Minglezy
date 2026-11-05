import MinglezyCore
import MinglezyUI
import SwiftUI

/// Écran de création ou de modification d'une tâche, présenté en feuille.
public struct TaskEditorScreen: View {
    @State private var model: TaskEditorModel
    @FocusState private var titleFocused: Bool
    @State private var showSpacePicker = false
    @State private var space: Space?
    @State private var newNote: Note?
    @State private var showsNotePicker = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    private let services: AppServices
    private let isNew: Bool
    private let onSaved: ((TaskItem) -> Void)?

    /// - Parameter onSaved: appelé à la fermeture, quand la tâche est bien enregistrée. Une note s'en sert pour lier
    ///   la ligne qui vient d'en faire une tâche (décision D58).
    public init(task: TaskItem, services: AppServices, isNew: Bool, onSaved: ((TaskItem) -> Void)? = nil) {
        _model = State(initialValue: TaskEditorModel(task: task, services: services, isNew: isNew))
        self.services = services
        self.isNew = isNew
        self.onSaved = onSaved
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("", text: $model.title, prompt: Text("Titre", bundle: .module), axis: .vertical)
                        .focused($titleFocused)
                        .accessibilityIdentifier("task.title")
                    TextField("", text: $model.details, prompt: Text("Détails", bundle: .module), axis: .vertical)
                        .lineLimit(2...6)
                        .accessibilityIdentifier("task.details")
                }

                Section {
                    Toggle(isOn: Binding(get: { model.dueDate != nil }, set: { model.setDueEnabled($0) })) {
                        Text("Échéance", bundle: .module)
                    }
                    if model.dueDate != nil {
                        DatePicker(
                            selection: Binding(
                                get: { model.dueDate ?? .now },
                                set: { model.dueDate = Calendar.current.startOfDay(for: $0) }
                            ),
                            displayedComponents: .date
                        ) {
                            Text("Date", bundle: .module)
                        }
                        Picker(selection: $model.recurrence) {
                            Text("Jamais", bundle: .module).tag(Recurrence?.none)
                            Text("Chaque jour", bundle: .module).tag(Recurrence?.some(.daily))
                            Text("Chaque semaine", bundle: .module).tag(Recurrence?.some(.weekly))
                            Text("Chaque mois", bundle: .module).tag(Recurrence?.some(.monthly))
                            Text("Chaque année", bundle: .module).tag(Recurrence?.some(.yearly))
                        } label: {
                            Text("Répéter", bundle: .module)
                        }
                        .accessibilityIdentifier("task.repeat")
                    }
                    Picker(selection: $model.priority) {
                        Text("Aucune", bundle: .module).tag(TaskItem.Priority.unset)
                        Text("Basse", bundle: .module).tag(TaskItem.Priority.low)
                        Text("Moyenne", bundle: .module).tag(TaskItem.Priority.medium)
                        Text("Haute", bundle: .module).tag(TaskItem.Priority.high)
                    } label: {
                        Text("Priorité", bundle: .module)
                    }
                    .pickerStyle(.segmented)
                }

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
                    }
                }

                TaskChecklistSection(model: model)

                TaskNoteSection(model: model, services: services, creating: $newNote, showsPicker: $showsNotePicker)

                Section {
                    Button {
                        showSpacePicker = true
                    } label: {
                        HStack {
                            Label {
                                Text("Dossier", bundle: .module)
                            } icon: {
                                Image(systemName: space == nil ? "tray" : "folder")
                            }
                            Spacer()
                            if let space {
                                Text(space.name).foregroundStyle(.readableSecondary)
                            } else {
                                Text("Sans dossier", bundle: .module).foregroundStyle(.readableSecondary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("task.space")

                    Toggle(isOn: $model.isFavorite) {
                        Label {
                            Text("Favori", bundle: .module)
                        } icon: {
                            Image(systemName: "star")
                        }
                    }
                }

                if model.canDelete {
                    Section {
                        Button(role: .destructive) {
                            Task {
                                await model.delete()
                                dismiss()
                            }
                        } label: {
                            Text("Supprimer la tâche", bundle: .module)
                        }
                    }
                }
            }
            .navigationDestination(item: $newNote) { note in
                NoteEditorView(note: note, services: services)
            }
            .navigationTitle(isNew ? Text("Nouvelle tâche", bundle: .module) : Text("Tâche", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Terminé", bundle: .module)
                    }
                    .accessibilityIdentifier("task.done")
                }
            }
            .alert(
                Text("Les notifications sont désactivées", bundle: .module),
                isPresented: $model.showsPermissionAlert
            ) {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Text("Ouvrir les réglages", bundle: .module)
                }
                Button(role: .cancel) {
                } label: {
                    Text("Annuler", bundle: .module)
                }
            } message: {
                Text(
                    "Pour recevoir ce rappel, autorise les notifications pour Minglezy dans les réglages de ton iPhone.",
                    bundle: .module
                )
            }
        }
        .sheet(isPresented: $showsNotePicker) {
            TaskNotePickerSheet(services: services) { model.sourceNoteId = $0.id }
        }
        .sheet(isPresented: $showSpacePicker) {
            SpacePickerSheet(services: services, currentSpaceId: model.spaceId) { model.spaceId = $0 }
        }
        .task(id: model.spaceId) {
            space = await services.liveSpace(id: model.spaceId)
        }
        .onAppear {
            if isNew { titleFocused = true }
        }
        .onDisappear {
            Task {
                await model.finish()
                if let saved = model.savedTask { onSaved?(saved) }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            Task { await model.flush() }
        }
    }

    private func setReminder(_ enabled: Bool) {
        Task { await model.setReminderEnabled(enabled) }
    }
}
