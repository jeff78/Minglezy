import MinglezyCore
import SwiftUI

/// Les dossiers, avec l'accès à la corbeille.
public struct SpacesView: View {
    private let services: AppServices
    @State private var model = SpaceOverviewModel()
    @State private var editing: SpaceEditing?
    @State private var showsSettings = false

    public init(services: AppServices) {
        self.services = services
    }

    /// L'espace ouvert dans la feuille de modification ou de création.
    private struct SpaceEditing: Identifiable {
        let space: Space
        let isNew: Bool
        var id: UUID { space.id }
    }

    public var body: some View {
        let tree = model.overview.tree
        Group {
            if !model.hasLoaded {
                // Une vue vide n'exécuterait jamais le chargement ci-dessous : on garde toujours un contenu.
                Color.clear
            } else if tree.roots.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Aucun dossier", bundle: .module)
                    } icon: {
                        Image(systemName: "folder")
                    }
                } description: {
                    Text("Range tes notes et tes tâches dans des dossiers.", bundle: .module)
                } actions: {
                    Button {
                        editing = SpaceEditing(space: Space(name: ""), isNew: true)
                    } label: {
                        Text("Créer un dossier", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("spaces.add")
                }
            } else {
                List {
                    ForEach(tree.roots) { space in row(for: space) }
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .navigationTitle(Text("Dossiers", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: TrashRoute()) {
                    Image(systemName: "trash")
                }
                .accessibilityLabel(Text("Corbeille", bundle: .module))
                .accessibilityIdentifier("spaces.trash")
            }
            SettingsToolbarItem(isPresented: $showsSettings)
        }
        .settingsSheet(isPresented: $showsSettings, services: services)
        .navigationDestination(for: SpaceRoute.self) { route in
            SpaceDetailView(spaceId: route.id, services: services)
        }
        .navigationDestination(for: TrashRoute.self) { _ in
            TrashView(services: services)
        }
        .task { await model.observe(services.spaces) }
        .sheet(item: $editing) { target in
            SpaceEditorScreen(space: target.space, services: services, isNew: target.isNew)
        }
    }

    private func row(for space: Space) -> some View {
        NavigationLink(value: SpaceRoute(id: space.id)) {
            SpaceRow(
                space: space,
                noteCount: model.overview.noteCounts[space.id] ?? 0,
                taskCount: model.overview.taskCounts[space.id] ?? 0
            )
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                Task { try? await services.spaces.trash(id: space.id) }
            } label: {
                Label {
                    Text("Supprimer", bundle: .module)
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }
        .contextMenu {
            Button {
                editing = SpaceEditing(space: space, isNew: false)
            } label: {
                Label {
                    Text("Modifier", bundle: .module)
                } icon: {
                    Image(systemName: "pencil")
                }
            }
            Button(role: .destructive) {
                Task { try? await services.spaces.trash(id: space.id) }
            } label: {
                Label {
                    Text("Supprimer", bundle: .module)
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { SpacesView(services: services) }
    }
}
