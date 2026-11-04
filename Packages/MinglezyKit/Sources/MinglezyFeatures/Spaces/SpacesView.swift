import MinglezyCore
import SwiftUI

/// Dossiers et projets, avec l'accès à la corbeille.
public struct SpacesView: View {
    private let services: AppServices
    @State private var model = SpaceOverviewModel()
    @State private var editing: SpaceEditing?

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
                        Text("Aucun espace", bundle: .module)
                    } icon: {
                        Image(systemName: "folder")
                    }
                } description: {
                    Text("Range tes notes dans des dossiers et suis tes projets ici.", bundle: .module)
                } actions: {
                    Button {
                        editing = SpaceEditing(space: Space(kind: .folder, name: ""), isNew: true)
                    } label: {
                        Text("Créer un dossier", bundle: .module)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("spaces.add")
                    Button {
                        editing = SpaceEditing(space: Space(kind: .project, name: ""), isNew: true)
                    } label: {
                        Text("Créer un projet", bundle: .module)
                    }
                }
            } else {
                List {
                    section(Text("Dossiers", bundle: .module), spaces: tree.roots.filter { $0.kind == .folder })
                    section(
                        Text("Projets", bundle: .module),
                        spaces: tree.roots.filter { $0.kind == .project && $0.status == .active }
                    )
                    section(
                        Text("Projets terminés", bundle: .module),
                        spaces: tree.roots.filter { $0.kind == .project && $0.status == .done }
                    )
                }
                .contentMargins(.bottom, 80, for: .scrollContent)
            }
        }
        .navigationTitle(Text("Espaces", bundle: .module))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: TrashRoute()) {
                    Image(systemName: "trash")
                }
                .accessibilityLabel(Text("Corbeille", bundle: .module))
                .accessibilityIdentifier("spaces.trash")
            }
        }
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

    @ViewBuilder
    private func section(_ title: Text, spaces: [Space]) -> some View {
        if !spaces.isEmpty {
            Section {
                ForEach(spaces) { space in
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
            } header: {
                title
            }
        }
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { SpacesView(services: services) }
    }
}
