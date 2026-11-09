import MinglezyCore
import SwiftUI

/// Les dossiers (ceux qu'on a épinglés en tête), les dossiers intelligents et les étiquettes, avec l'accès aux notes
/// supprimées récemment.
public struct SpacesView: View {
    private let services: AppServices
    @State private var model = SpaceOverviewModel()
    @State private var library = SpaceLibraryModel()
    @State private var editing: SpaceEditing?
    @State private var showsSmartFolderCreation = false
    @State private var plusGate = PlusGate()
    @State private var openedTag: TagRoute?
    @State private var showsAllTags = false
    @State private var showsSettings = false
    /// Le tri des dossiers, retenu d'un lancement à l'autre (D109).
    @State private var sort = SpaceListPreferences.sort
    /// Le choix de plusieurs dossiers à supprimer (D111).
    @State private var selecting = SelectionModel()
    /// Les dossiers partagés, par identifiant de la racine du partage (décision D113).
    @State private var shared: [UUID: ShareInfo] = [:]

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
            } else if tree.roots.isEmpty && library.smartFolders.isEmpty && library.tags.isEmpty {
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
                    pinnedSection
                    // Pendant le choix, seuls les dossiers comptent : un toucher sur une étiquette ou un dossier intelligent ouvrirait autre chose.
                    if !selecting.isSelecting {
                        tagsSection
                        smartFoldersSection
                    }
                    if !tree.roots.isEmpty {
                        Section {
                            ForEach(sort.sorted(tree.roots)) { space in row(for: space) }
                        } header: {
                            Text("Dossiers", bundle: .module)
                        }
                    }
                }
            }
        }
        .navigationTitle(Text("Dossiers", bundle: .module))
        .toolbarVisibility(selecting.isSelecting ? .hidden : .automatic, for: .tabBar)
        // Les dossiers qu'on voit : « Tout sélectionner » les prend, et rien d'autre n'est supprimé (D111).
        .onChange(of: sort.sorted(tree.roots).map(\.id), initial: true) { _, ids in
            selecting.visibleIds = ids
        }
        .toolbar {
            if selecting.isSelecting {
                SelectionToolbar(model: selecting, prefix: "spaces") { ids in await services.discardSpaces(ids: ids) }
            } else {
                normalToolbar
            }
        }
        .settingsSheet(isPresented: $showsSettings, services: services)
        .navigationDestination(for: SpaceRoute.self) { route in
            SpaceDetailView(spaceId: route.id, services: services)
        }
        .navigationDestination(for: TrashRoute.self) { _ in
            TrashView(services: services)
        }
        .navigationDestination(for: SmartFolderRoute.self) { route in
            NoteCollectionView(services: services, mode: .smartFolder(route.id))
        }
        .navigationDestination(isPresented: $showsAllTags) {
            TagListView(tags: library.tags) { openedTag = TagRoute(tag: $0) }
        }
        .navigationDestination(item: $openedTag) { route in
            NoteCollectionView(services: services, mode: .tag(route.tag))
        }
        .onChange(of: sort) { _, sort in SpaceListPreferences.sort = sort }
        .task { await model.observe(services.spaces) }
        .task {
            do {
                for try await map in services.shares.observeAll() { shared = map }
            } catch {}
        }
        .task { await library.observeNotes(services.notes) }
        .task { await library.observeSmartFolders(services.smartFolders) }
        .plusGated(by: plusGate, services: services)
        .onChange(of: tree) { _, tree in library.update(tree: tree) }
        .sheet(isPresented: $showsSmartFolderCreation) {
            SmartFolderCreationSheet(services: services, tags: library.allTags, tree: tree)
        }
        .sheet(item: $editing) { target in
            SpaceEditorScreen(space: target.space, services: services, isNew: target.isNew)
        }
    }

    @ViewBuilder
    private var pinnedSection: some View {
        let pinned = sort.sorted(model.overview.tree.flattened.map(\.space).filter(\.isPinned))
        if !pinned.isEmpty {
            Section {
                ForEach(pinned) { space in row(for: space) }
            } header: {
                Text("Épinglés", bundle: .module)
            }
        }
    }

    @ViewBuilder
    private var tagsSection: some View {
        if !library.tags.isEmpty {
            Section {
                let visible = TagCount.visible(from: library.tags)
                FlowLayout(spacing: 8) {
                    ForEach(visible.shown) { entry in
                        Button {
                            openedTag = TagRoute(tag: entry.tag)
                        } label: {
                            Text(NoteTags.display(entry.tag))
                                .font(.subheadline)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color.accentColor.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityIdentifier("tag.open.\(entry.tag)")
                    }
                }
                .padding(.vertical, 4)
                if visible.hidden > 0 {
                    Button {
                        showsAllTags = true
                    } label: {
                        HStack {
                            Text("Toutes les étiquettes (\(library.tags.count))", bundle: .module)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityIdentifier("tags.all")
                }
            } header: {
                Text("Étiquettes", bundle: .module)
            }
        }
    }

    @ViewBuilder
    private var smartFoldersSection: some View {
        if !library.smartFolders.isEmpty {
            Section {
                ForEach(library.smartFolders) { folder in
                    NavigationLink(value: SmartFolderRoute(id: folder.id)) {
                        HStack(spacing: 12) {
                            Image(systemName: "folder.badge.gearshape")
                                .font(.title3)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 28)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(folder.name)
                                if let summary = SpaceCountText.summary(notes: library.count(of: folder), tasks: 0) {
                                    Text(summary)
                                        .font(.caption)
                                        .foregroundStyle(.readableSecondary)
                                }
                            }
                        }
                        .padding(.vertical, 2)
                        .accessibilityElement(children: .combine)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            Task { try? await services.smartFolders.delete(id: folder.id) }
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
                Text("Dossiers intelligents", bundle: .module)
            }
        }
    }

    private func pinLabel(_ space: Space) -> some View {
        Label {
            space.isPinned ? Text("Désépingler", bundle: .module) : Text("Épingler", bundle: .module)
        } icon: {
            Image(systemName: space.isPinned ? "pin.slash" : "pin")
        }
    }

    /// Un dossier est partagé s'il est la racine d'un partage ou dans un dossier partagé.
    private func isShared(_ space: Space) -> Bool {
        shared[space.id] != nil || space.parentId.flatMap { shared[$0] } != nil
    }

    /// Supprimer un dossier, ou le quitter quand une autre personne l'a partagé.
    @ViewBuilder
    private func removeLabel(for space: Space) -> some View {
        if shared[space.id]?.isReceived == true {
            Label {
                Text("Quitter le dossier", bundle: .module)
            } icon: {
                Image(systemName: "rectangle.portrait.and.arrow.right")
            }
        } else {
            Label {
                Text("Supprimer", bundle: .module)
            } icon: {
                Image(systemName: "trash")
            }
        }
    }

    @ViewBuilder
    private func row(for space: Space) -> some View {
        if selecting.isSelecting {
            SpaceRow(
                space: space,
                noteCount: model.overview.noteCounts[space.id] ?? 0,
                taskCount: model.overview.taskCounts[space.id] ?? 0,
                isPinned: space.isPinned,
                isShared: isShared(space)
            )
            .selectable(space.id, in: selecting)
        } else {
            normalRow(for: space)
        }
    }

    private func normalRow(for space: Space) -> some View {
        NavigationLink(value: SpaceRoute(id: space.id)) {
            SpaceRow(
                space: space,
                noteCount: model.overview.noteCounts[space.id] ?? 0,
                taskCount: model.overview.taskCounts[space.id] ?? 0,
                isPinned: space.isPinned,
                isShared: isShared(space)
            )
        }
        .swipeActions(edge: .leading) {
            Button {
                Task { try? await services.spaces.setPinned(!space.isPinned, id: space.id) }
            } label: {
                pinLabel(space)
            }
            .tint(.orange)
        }
        .swipeActions(edge: .trailing) {
            Button(role: .destructive) {
                Task { await services.discardSpaces(ids: [space.id]) }
            } label: {
                removeLabel(for: space)
            }
        }
        .contextMenu {
            Button {
                Task { try? await services.spaces.setPinned(!space.isPinned, id: space.id) }
            } label: {
                pinLabel(space)
            }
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
                Task { await services.discardSpaces(ids: [space.id]) }
            } label: {
                removeLabel(for: space)
            }
        }
    }
}

/// Ce qui est retenu d'un lancement à l'autre pour la liste des dossiers : son tri (D109).
enum SpaceListPreferences {
    static let sortKey = "spacesSort"

    static var sort: SpaceSort {
        get {
            UserDefaults.standard.data(forKey: sortKey).flatMap { try? JSONDecoder().decode(SpaceSort.self, from: $0) } ?? SpaceSort()
        }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: sortKey) }
    }
}

extension SpacesView {
    // MARK: - Barre du haut

    @ToolbarContentBuilder
    private var normalToolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            Menu {
                Button {
                    // Créer un dossier intelligent est une fonction Plus. Ceux qui existent déjà restent ouverts sans abonnement.
                    plusGate.perform(.smartFolders, entitlements: services.entitlements) { showsSmartFolderCreation = true }
                } label: {
                    Label {
                        Text("Nouveau dossier intelligent", bundle: .module)
                    } icon: {
                        Image(systemName: "folder.badge.gearshape")
                    }
                }
                .accessibilityIdentifier("spaces.newSmartFolder")
                Button {
                    selecting.start()
                } label: {
                    Label {
                        Text("Sélectionner", bundle: .module)
                    } icon: {
                        Image(systemName: "checkmark.circle")
                    }
                }
                .accessibilityIdentifier("spaces.select")
                Divider()
                sortMenu
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel(Text("Options", bundle: .module))
            .accessibilityIdentifier("spaces.options")
            NavigationLink(value: TrashRoute()) {
                Image(systemName: "trash")
            }
            .accessibilityLabel(Text("Supprimées récemment", bundle: .module))
            .accessibilityIdentifier("spaces.trash")
        }
        SettingsToolbarItem(isPresented: $showsSettings)
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                editing = SpaceEditing(space: Space(name: ""), isNew: true)
            } label: {
                Label {
                    Text("Nouveau dossier", bundle: .module)
                } icon: {
                    Image(systemName: "folder.badge.plus")
                }
            }
            .accessibilityIdentifier("create.folder")
        }
    }

    /// Les dossiers épinglés, en tête. Ils restent aussi à leur place dans la liste des dossiers, qui garde son rangement.
    /// Les mêmes choix que pour les notes : le critère, puis le sens.
    @ViewBuilder
    private var sortMenu: some View {
        Picker(selection: Binding(get: { sort.key }, set: { sort = SpaceSort(key: $0) })) {
            Text("Date de modification", bundle: .module).tag(SpaceSort.Key.modified)
            Text("Date de création", bundle: .module).tag(SpaceSort.Key.created)
            Text("Nom", bundle: .module).tag(SpaceSort.Key.name)
        } label: {
            Text("Trier par", bundle: .module)
        }
        .accessibilityIdentifier("spaces.sort.key")
        Picker(selection: Binding(get: { sort.ascending }, set: { sort.ascending = $0 })) {
            if sort.key == .name {
                Text("De A à Z", bundle: .module).tag(true)
                Text("De Z à A", bundle: .module).tag(false)
            } else {
                Text("Du plus récent", bundle: .module).tag(false)
                Text("Du plus ancien", bundle: .module).tag(true)
            }
        } label: {
            Text("Ordre", bundle: .module)
        }
        .accessibilityIdentifier("spaces.sort.order")
    }
}

#Preview {
    if let services = try? AppServices.inMemory() {
        NavigationStack { SpacesView(services: services) }
    }
}
