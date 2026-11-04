import MinglezyCore
import SwiftUI

/// Écran de création ou de modification d'un dossier ou d'un projet, présenté en feuille.
public struct SpaceEditorScreen: View {
    @State private var model: SpaceEditorModel
    @FocusState private var nameFocused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private let services: AppServices
    private let isNew: Bool

    public init(space: Space, services: AppServices, isNew: Bool) {
        _model = State(initialValue: SpaceEditorModel(space: space, services: services, isNew: isNew))
        self.services = services
        self.isNew = isNew
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("", text: $model.name, prompt: Text("Nom", bundle: .module))
                        .focused($nameFocused)
                        .accessibilityIdentifier("space.name")
                }

                if !model.hasChildren {
                    Section {
                        Picker(selection: $model.kind) {
                            Text("Dossier", bundle: .module).tag(Space.Kind.folder)
                            Text("Projet", bundle: .module).tag(Space.Kind.project)
                        } label: {
                            Text("Type", bundle: .module)
                        }
                        .pickerStyle(.segmented)
                    } footer: {
                        Text(
                            "Un dossier sert à ranger. Un projet a un objectif, ses tâches ouvertes en haut et un statut.",
                            bundle: .module
                        )
                    }
                }

                if model.kind == .project {
                    Section {
                        Picker(selection: $model.status) {
                            Text("Actif", bundle: .module).tag(Space.Status.active)
                            Text("Terminé", bundle: .module).tag(Space.Status.done)
                        } label: {
                            Text("Statut", bundle: .module)
                        }
                        .pickerStyle(.segmented)
                    }
                }

                if !model.parentChoices.isEmpty || model.parentId != nil {
                    Section {
                        Picker(selection: $model.parentId) {
                            Text("Aucun", bundle: .module).tag(UUID?.none)
                            ForEach(model.parentChoices) { folder in
                                Text(folder.name).tag(UUID?.some(folder.id))
                            }
                        } label: {
                            Text("Dans le dossier", bundle: .module)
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
                            Text("Supprimer", bundle: .module)
                        }
                    } footer: {
                        Text("Les notes et les tâches qu'il contient ne sont pas supprimées.", bundle: .module)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Terminé", bundle: .module)
                    }
                    .accessibilityIdentifier("space.done")
                }
            }
            .task {
                do {
                    for try await overview in services.spaces.observeOverview() {
                        model.update(overview)
                    }
                } catch {}
            }
        }
        .onAppear {
            if isNew { nameFocused = true }
        }
        .onDisappear {
            Task { await model.finish() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            Task { await model.flush() }
        }
    }

    private var title: Text {
        switch (isNew, model.kind) {
        case (true, .folder): Text("Nouveau dossier", bundle: .module)
        case (true, .project): Text("Nouveau projet", bundle: .module)
        case (false, .folder): Text("Dossier", bundle: .module)
        case (false, .project): Text("Projet", bundle: .module)
        }
    }
}
