import MinglezyCore
import MinglezyUI
import SwiftUI

/// Une liste de notes qu'on peut trier, filtrer, afficher en lignes ou en vignettes et dont on peut choisir plusieurs notes
/// d'un coup (décisions D80 et D81). Elle sert à l'onglet Notes, à une étiquette et à un dossier intelligent.
struct NoteCollectionView: View {
    enum Mode: Hashable {
        /// Toutes les notes.
        case all
        /// Les notes d'une étiquette. Le filtre part de là et peut être précisé.
        case tag(String)
        /// Un dossier intelligent : ses critères sont le filtre, et le modifier les enregistre.
        case smartFolder(UUID)
    }

    let services: AppServices
    let mode: Mode

    @State private var model = NoteCollectionModel()
    @State private var moving: MoveTarget?
    @State private var showsFilter = false
    /// L'écran d'abonnement de la fonction Plus des dossiers intelligents (décision D127).
    @State private var plusGate = PlusGate()
    /// Vrai quand la feuille de filtre s'est fermée parce que « Enregistrer comme dossier intelligent » demande Plus.
    @State private var filterNeedsPlus = false
    @State private var showsSettings = false
    @State private var isSelecting = false
    @State private var selection = Set<UUID>()
    @State private var smartFolder: SmartFolder?
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmingDelete = false
    /// La note neuve poussée dans la pile, et la tâche neuve ouverte en feuille (D131).
    @State private var newNote: NoteOpening?
    @State private var newTask: TaskItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(NoteOpener.self) private var opener: NoteOpener?

    init(services: AppServices, mode: Mode = .all) {
        self.services = services
        self.mode = mode
        let model = NoteCollectionModel()
        if case .tag(let tag) = mode { model.filter.tags = [tag] }
        _model = State(initialValue: model)
    }

    var body: some View {
        content
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.large)
            .toolbar { toolbar }
            .toolbarVisibility(isSelecting ? .hidden : .automatic, for: .tabBar)
            .safeAreaInset(edge: .top, spacing: 0) { filterSummary }
            .navigationDestination(for: NoteRoute.self) { route in
                NoteRouteView(id: route.id, services: services)
            }
            .noteOpening($newNote, services: services)
            .sheet(item: $newTask) { task in
                TaskEditorScreen(task: task, services: services, isNew: true)
            }
            // La première note, un lien vers une note ou un document reçu arrivent par l'onglet Notes.
            .task(id: opener?.request) {
                guard mode == .all, let request = opener?.take() else { return }
                newNote = request
            }
            .task { await model.observeNotes(services.notes) }
            .task { await model.observeSpaces(services.spaces) }
            .task { await observeSmartFolder() }
            .onChange(of: model.filter) { _, filter in saveSmartFolder(filter) }
            .onChange(of: moving?.id) { _, id in
                if id == nil, isSelecting { stopSelecting() }
            }
            .moveSheet($moving, services: services)
            .sheet(
                isPresented: $showsFilter,
                onDismiss: {
                    // L'écran d'abonnement attend que la feuille de filtre soit fermée pour s'ouvrir.
                    if filterNeedsPlus {
                        filterNeedsPlus = false
                        plusGate.present()
                    }
                },
                content: {
                    NoteFilterSheet(
                        filter: $model.filter,
                        tags: model.tags,
                        tree: model.tree,
                        saveAsSmartFolder: !isSmartFolder ? { name in saveNewSmartFolder(named: name) } : nil,
                        isSmartFolderUnlocked: { [entitlements = services.entitlements] in
                            await entitlements.canUse(.smartFolders)
                        },
                        onSmartFolderLocked: { filterNeedsPlus = true }
                    )
                }
            )
            .plusGated(by: plusGate, services: services)
            .settingsSheet(isPresented: $showsSettings, services: services)
            .alert(Text("Renommer le dossier intelligent", bundle: .module), isPresented: $renaming) {
                TextField(text: $newName) { Text("Nom", bundle: .module) }
                Button {
                    rename()
                } label: {
                    Text("Renommer", bundle: .module)
                }
                Button(role: .cancel) {} label: { Text("Annuler", bundle: .module) }
            }
            .confirmationDialog(
                Text("Supprimer ce dossier intelligent ?", bundle: .module),
                isPresented: $confirmingDelete,
                titleVisibility: .visible
            ) {
                Button(role: .destructive) {
                    deleteSmartFolder()
                } label: {
                    Text("Supprimer", bundle: .module)
                }
            } message: {
                Text("Tes notes ne sont pas touchées.", bundle: .module)
            }
    }

    // MARK: - Contenu

    @ViewBuilder
    private var content: some View {
        if !model.hasLoaded || (isSmartFolder && smartFolder == nil) {
            // Une vue vide n'exécuterait jamais le chargement : on garde toujours un contenu.
            // Un dossier intelligent attend ses critères, sinon il montrerait toutes les notes un instant.
            Color.clear
        } else if model.isEmptyLibrary {
            ContentUnavailableView {
                Label {
                    Text("Tout commence ici", bundle: .module)
                } icon: {
                    Image(systemName: "note.text")
                }
            } description: {
                Text("Tes notes apparaîtront ici.", bundle: .module)
            } actions: {
                Button {
                    createNote()
                } label: {
                    Text("Écrire une note", bundle: .module)
                }
                .accessibilityIdentifier("notes.empty.create")
            }
        } else if model.sections.isEmpty {
            ContentUnavailableView {
                Label {
                    Text("Aucune note ne correspond", bundle: .module)
                } icon: {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                }
            } description: {
                Text("Change les critères pour en voir plus.", bundle: .module)
            } actions: {
                Button {
                    if !isSmartFolder { model.filter = NoteFilter() } else { openFilter() }
                } label: {
                    !isSmartFolder ? Text("Effacer les critères", bundle: .module) : Text("Modifier les critères", bundle: .module)
                }
            }
        } else if model.layout == .gallery {
            gallery
        } else {
            list
        }
    }

    @ViewBuilder
    private var list: some View {
        if isSelecting {
            List(selection: $selection) {
                listSections
            }
            .environment(\.editMode, .constant(.active))
        } else {
            List {
                listSections
            }
        }
    }

    private var listSections: some View {
        ForEach(model.sections) { section in
            Section {
                ForEach(section.items) { item in row(item) }
            } header: {
                section.kind.title
            }
        }
    }

    @ViewBuilder
    private func row(_ item: NoteListItem) -> some View {
        let content = NoteRow(item: item, date: model.date(of: item))
        if isSelecting {
            content.tag(item.id)
        } else {
            NavigationLink(value: NoteRoute(id: item.id)) { content }
                .noteActions(item, services: services, moving: $moving)
        }
    }

    private var gallery: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 16, pinnedViews: [.sectionHeaders]) {
                ForEach(model.sections) { section in
                    Section {
                        ForEach(section.items) { item in card(item) }
                    } header: {
                        section.kind.title
                            .font(.headline)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                            .background(.background)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    @ViewBuilder
    private func card(_ item: NoteListItem) -> some View {
        let card = NoteCard(item: item, date: model.date(of: item), attachments: services.attachments)
        if isSelecting {
            Button {
                toggleSelection(item.id)
            } label: {
                card.overlay(alignment: .topTrailing) {
                    Image(systemName: selection.contains(item.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(selection.contains(item.id) ? Color.accentColor : Color.secondary)
                        .padding(8)
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selection.contains(item.id) ? .isSelected : [])
        } else {
            NavigationLink(value: NoteRoute(id: item.id)) { card }
                .buttonStyle(.plain)
                .noteActions(item, services: services, moving: $moving)
        }
    }

    /// Le nombre de notes et un bouton pour effacer, tant qu'un filtre est posé sur une liste qui n'est pas un dossier
    /// intelligent. Sans cela, un filtre oublié cacherait des notes sans le dire.
    @ViewBuilder
    private var filterSummary: some View {
        if model.hasLoaded, !model.filter.isEmpty, !isSmartFolder, !model.isEmptyLibrary {
            HStack {
                Image(systemName: "line.3.horizontal.decrease.circle.fill")
                    .foregroundStyle(Color.accentColor)
                Text(SpaceCountText.summary(notes: model.matchCount, tasks: 0) ?? String(localized: "Aucune note", bundle: .module))
                    .font(.subheadline)
                Spacer()
                Button {
                    model.filter = NoteFilter()
                } label: {
                    Text("Effacer", bundle: .module)
                        .font(.subheadline)
                }
                .accessibilityIdentifier("filter.summary.clear")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(.bar)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("filter.summary")
        }
    }
}

extension NoteCollectionView {
    // MARK: - Titre et barre d'outils

    private var title: Text {
        switch mode {
        case .all: Text("Notes", bundle: .module)
        case .tag(let tag): Text(verbatim: NoteTags.display(tag))
        case .smartFolder: Text(verbatim: smartFolder?.name ?? "")
        }
    }

    private var isSmartFolder: Bool {
        if case .smartFolder = mode { true } else { false }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if isSelecting {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    selectionMenu
                } label: {
                    Label {
                        Text("Actions", bundle: .module)
                    } icon: {
                        Image(systemName: "ellipsis")
                    }
                }
                .accessibilityIdentifier("notes.selection.actions")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    stopSelecting()
                } label: {
                    Text("OK", bundle: .module)
                }
                .accessibilityIdentifier("notes.selection.done")
            }
        } else {
            // Deux boutons, comme dans Notes : le menu « … », puis la création (D132).
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    optionsMenu
                } label: {
                    Label {
                        Text("Options", bundle: .module)
                    } icon: {
                        Image(systemName: "ellipsis")
                    }
                }
                .accessibilityIdentifier("notes.options")
            }
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            NewNoteToolbarItem(onNote: createNote, onTask: { newTask = TaskItem() })
        }
    }

    /// Une note neuve, poussée dans la pile avec le clavier ouvert.
    private func createNote() {
        newNote = NoteOpening(note: Note(), isNew: true)
    }

    @ViewBuilder
    private var optionsMenu: some View {
        Button {
            isSelecting = true
        } label: {
            Label {
                Text("Sélectionner", bundle: .module)
            } icon: {
                Image(systemName: "checkmark.circle")
            }
        }
        .accessibilityIdentifier("notes.select")

        Button {
            openFilter()
        } label: {
            Label {
                model.filter.isEmpty ? Text("Filtrer", bundle: .module) : Text("Modifier le filtre", bundle: .module)
            } icon: {
                Image(systemName: "line.3.horizontal.decrease")
            }
        }
        .accessibilityIdentifier("notes.filter")

        // Le tri dans un sous-menu qui montre le choix en cours, comme dans Notes.
        Menu {
            Picker(selection: Binding(get: { model.sort.key }, set: { model.sort = NoteSort(key: $0) })) {
                Text("Date de modification", bundle: .module).tag(NoteSort.Key.modified)
                Text("Date de création", bundle: .module).tag(NoteSort.Key.created)
                Text("Titre", bundle: .module).tag(NoteSort.Key.title)
            } label: {
                Text("Trier par", bundle: .module)
            }
            .pickerStyle(.inline)
            Picker(selection: Binding(get: { model.sort.ascending }, set: { model.sort.ascending = $0 })) {
                if model.sort.key == .title {
                    Text("De A à Z", bundle: .module).tag(true)
                    Text("De Z à A", bundle: .module).tag(false)
                } else {
                    Text("Du plus récent", bundle: .module).tag(false)
                    Text("Du plus ancien", bundle: .module).tag(true)
                }
            } label: {
                Text("Ordre", bundle: .module)
            }
            .pickerStyle(.inline)
        } label: {
            Label {
                Text("Trier par", bundle: .module)
            } icon: {
                Image(systemName: "arrow.up.arrow.down")
            }
        }
        .accessibilityIdentifier("notes.sort")

        Picker(selection: $model.layout) {
            Label {
                Text("Liste", bundle: .module)
            } icon: {
                Image(systemName: "list.bullet")
            }
            .tag(NoteLayout.list)
            Label {
                Text("Galerie", bundle: .module)
            } icon: {
                Image(systemName: "square.grid.2x2")
            }
            .tag(NoteLayout.gallery)
        } label: {
            Text("Afficher en", bundle: .module)
        }

        if isSmartFolder {
            Divider()
            Button {
                newName = smartFolder?.name ?? ""
                renaming = true
            } label: {
                Label {
                    Text("Renommer", bundle: .module)
                } icon: {
                    Image(systemName: "pencil")
                }
            }
            Button(role: .destructive) {
                confirmingDelete = true
            } label: {
                Label {
                    Text("Supprimer le dossier intelligent", bundle: .module)
                } icon: {
                    Image(systemName: "trash")
                }
            }
        }

        if mode == .all {
            SettingsMenuButton(isPresented: $showsSettings)
        }
    }

    // MARK: - Sélection

    @ViewBuilder
    private var selectionMenu: some View {
        let visible = model.sections.flatMap(\.items)
        let chosen = visible.filter { selection.contains($0.id) }
        Button {
            selection = Set(visible.map(\.id))
        } label: {
            Label {
                Text("Tout sélectionner", bundle: .module)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
        }
        Button {
            moving = .notes(chosen.map(\.id))
        } label: {
            Label {
                Text("Ranger dans", bundle: .module)
            } icon: {
                Image(systemName: "folder")
            }
        }
        .disabled(chosen.isEmpty)
        Button {
            let pin = chosen.contains { !$0.isFavorite }
            Task {
                try? await services.notes.setFavorite(pin, ids: chosen.map(\.id))
                stopSelecting()
            }
        } label: {
            let pin = chosen.contains { !$0.isFavorite }
            Label {
                pin ? Text("Épingler", bundle: .module) : Text("Désépingler", bundle: .module)
            } icon: {
                Image(systemName: pin ? "pin" : "pin.slash")
            }
        }
        .disabled(chosen.isEmpty)
        Button(role: .destructive) {
            Task {
                await services.discardNotes(ids: chosen.map(\.id))
                stopSelecting()
            }
        } label: {
            Label {
                Text("Supprimer", bundle: .module)
            } icon: {
                Image(systemName: "trash")
            }
        }
        .disabled(chosen.isEmpty)
    }

    private func toggleSelection(_ id: UUID) {
        if selection.contains(id) { selection.remove(id) } else { selection.insert(id) }
    }

    private func stopSelecting() {
        isSelecting = false
        selection = []
    }

    // MARK: - Dossier intelligent

    /// Ouvre le filtre. Changer les critères d'un dossier intelligent est une fonction Plus (décision D127) : il reste ouvert et
    /// montre ses notes sans abonnement, mais ses critères ne se modifient plus.
    private func openFilter() {
        if isSmartFolder {
            plusGate.perform(.smartFolders, entitlements: services.entitlements) { showsFilter = true }
        } else {
            showsFilter = true
        }
    }

    private func observeSmartFolder() async {
        guard case .smartFolder(let id) = mode else { return }
        do {
            for try await folders in services.smartFolders.observeAll() {
                guard let folder = folders.first(where: { $0.id == id }) else {
                    // Supprimé (ici ou sur un autre appareil) : il n'y a plus rien à montrer.
                    if smartFolder != nil { dismiss() }
                    continue
                }
                smartFolder = folder
                if folder.filter != model.filter { model.filter = folder.filter }
            }
        } catch {}
    }

    /// Modifier les critères d'un dossier intelligent les enregistre.
    private func saveSmartFolder(_ filter: NoteFilter) {
        guard var folder = smartFolder, folder.filter != filter else { return }
        folder.filter = filter
        smartFolder = folder
        Task { try? await services.smartFolders.save(folder) }
    }

    private func saveNewSmartFolder(named name: String) {
        let folder = SmartFolder(name: name, filter: model.filter)
        Task { try? await services.smartFolders.save(folder) }
    }

    private func rename() {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var folder = smartFolder, !trimmed.isEmpty else { return }
        folder.name = trimmed
        smartFolder = folder
        Task { try? await services.smartFolders.save(folder) }
    }

    private func deleteSmartFolder() {
        guard let folder = smartFolder else { return }
        Task {
            try? await services.smartFolders.delete(id: folder.id)
            dismiss()
        }
    }
}
