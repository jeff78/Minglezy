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
    /// La feuille de la répétition personnalisée (D145).
    @State private var showsCustomRecurrence = false
    /// La porte des fonctions Plus de l'écran : rappels en plus et heure de la tâche (D128).
    @State private var plusGate = PlusGate()
    /// Vrai pendant qu'on demande s'il faut abandonner une tâche neuve déjà commencée.
    @State private var confirmsDiscard = false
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
                        Picker(selection: repeatChoice) {
                            Text("Jamais", bundle: .module).tag(RepeatChoice.never)
                            Text("Chaque jour", bundle: .module).tag(RepeatChoice.simple(.daily))
                            Text("Chaque semaine", bundle: .module).tag(RepeatChoice.simple(.weekly))
                            Text("Chaque mois", bundle: .module).tag(RepeatChoice.simple(.monthly))
                            Text("Chaque année", bundle: .module).tag(RepeatChoice.simple(.yearly))
                            Text("Personnalisée", bundle: .module).tag(RepeatChoice.custom)
                        } label: {
                            HStack {
                                Text("Répéter", bundle: .module)
                                if model.recurrenceRule == nil && !plusGate.allows(.customRecurrence) { PlusBadge() }
                            }
                        }
                        .accessibilityIdentifier("task.repeat")
                        // La répétition personnalisée se lit en entier, et se change d'un toucher (D145).
                        if let recurrence = model.recurrence, let rule = model.recurrenceRule {
                            Button {
                                openCustomRecurrence()
                            } label: {
                                HStack {
                                    Text(RecurrenceText.capitalized(RecurrenceText.summary(recurrence, rule: rule)))
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    Spacer(minLength: 8)
                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                        .accessibilityHidden(true)
                                }
                                .contentShape(Rectangle())
                            }
                            .tint(.primary)
                            .accessibilityHint(Text("Modifier la répétition", bundle: .module))
                            .accessibilityIdentifier("task.repeat.custom")
                        }
                        TaskTimeBlockSection(model: model, plusGate: plusGate, services: services)
                    }
                }

                // La priorité a sa ligne, avec son nom et un menu, comme dans Rappels (D135). Son cercle prend la couleur
                // que la case de la tâche aura dans la liste (D144).
                Section {
                    Picker(selection: $model.priority) {
                        Text("Aucune", bundle: .module).tag(TaskItem.Priority.unset)
                        Text("Basse", bundle: .module).tag(TaskItem.Priority.low)
                        Text("Moyenne", bundle: .module).tag(TaskItem.Priority.medium)
                        Text("Haute", bundle: .module).tag(TaskItem.Priority.high)
                    } label: {
                        Label {
                            Text("Priorité", bundle: .module)
                        } icon: {
                            PriorityCircle(priority: model.priority)
                        }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("task.priority")
                }

                TaskRemindersSection(model: model, plusGate: plusGate, services: services)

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
            .toolbar { toolbar }
            .confirmationDialog(
                Text("Abandonner cette tâche ?", bundle: .module),
                isPresented: $confirmsDiscard,
                titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    model.discard()
                    dismiss()
                } label: {
                    Text("Ne pas l'ajouter", bundle: .module)
                }
                .accessibilityIdentifier("task.discard")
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
        // Une tâche neuve déjà commencée ne se perd pas d'un geste : « Annuler » le demande d'abord.
        .interactiveDismissDisabled(isNew && model.canAdd)
        .plusGated(by: plusGate, services: services)
        .sheet(isPresented: $showsCustomRecurrence) {
            CustomRecurrenceSheet(
                recurrence: model.recurrence, rule: model.recurrenceRule, dueDate: model.dueDate ?? .now
            ) { recurrence, rule in
                model.recurrence = recurrence
                model.recurrenceRule = rule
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

    /// Le choix du menu « Répéter » : jamais, un rythme simple, ou une répétition personnalisée (D145).
    private enum RepeatChoice: Hashable {
        case never
        case simple(Recurrence)
        case custom
    }

    private var repeatChoice: Binding<RepeatChoice> {
        Binding {
            if model.recurrenceRule != nil { return .custom }
            return model.recurrence.map(RepeatChoice.simple) ?? .never
        } set: { choice in
            switch choice {
            case .never:
                model.recurrence = nil
            case .simple(let recurrence):
                model.recurrenceRule = nil
                model.recurrence = recurrence
            case .custom:
                openCustomRecurrence()
            }
        }
    }

    /// Créer ou changer une répétition personnalisée est réservé à Minglezy Plus. Une répétition déjà posée continue sans
    /// abonnement, et se retire en choisissant un autre rythme.
    private func openCustomRecurrence() {
        plusGate.perform(.customRecurrence, entitlements: services.entitlements) { showsCustomRecurrence = true }
    }

    /// Une tâche neuve se termine par « Annuler » ou « Ajouter », comme dans Rappels. Une tâche existante s'enregistre
    /// toute seule et se ferme avec la coche (D131 et D133).
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isNew {
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .cancel) {
                    if model.canAdd {
                        confirmsDiscard = true
                    } else {
                        model.discard()
                        dismiss()
                    }
                }
                .accessibilityIdentifier("task.cancel")
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) {
                    Task {
                        await model.add()
                        dismiss()
                    }
                } label: {
                    Text("Ajouter", bundle: .module)
                }
                .disabled(!model.canAdd)
                .accessibilityIdentifier("task.done")
            }
        } else {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) {
                    dismiss()
                }
                .accessibilityIdentifier("task.done")
            }
        }
    }
}
