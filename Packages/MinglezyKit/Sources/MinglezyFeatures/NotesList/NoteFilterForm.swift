import MinglezyCore
import MinglezyUI
import SwiftUI

/// Les critères d'un filtre de notes : étiquettes, dossier, contenu, dates. Sert au filtre d'une liste et aux règles
/// d'un dossier intelligent.
struct NoteFilterForm: View {
    @Binding var filter: NoteFilter
    let tags: [TagCount]
    let tree: SpaceTree

    /// Les étiquettes à montrer : les plus utilisées (toutes s'il y en a peu), celles déjà choisies, et celles choisies
    /// qui n'existent plus (pour pouvoir les retirer). Les autres sont dans la liste complète.
    private var visibleTags: (choices: [String], hidden: Int) {
        let visible = TagCount.visible(from: tags, selected: filter.tags)
        let known = tags.map(\.tag)
        return (visible.shown.map(\.tag) + filter.tags.filter { !known.contains($0) }, visible.hidden)
    }

    var body: some View {
        Section {
            let visible = visibleTags
            if visible.choices.isEmpty {
                Text("Aucune étiquette pour l'instant. Pour en créer une, écris un mot précédé d'un dièse dans une note, comme #voyage.", bundle: .module)
                    .foregroundStyle(.readableSecondary)
            } else {
                FlowLayout(spacing: 8) {
                    ForEach(visible.choices, id: \.self) { tag in
                        TagChip(tag: tag, isSelected: filter.tags.contains(tag)) { toggle(tag) }
                    }
                }
                .padding(.vertical, 4)
            }
            if visible.hidden > 0 {
                NavigationLink {
                    TagListView(tags: tags, selection: $filter.tags)
                } label: {
                    Text("Toutes les étiquettes (\(tags.count))", bundle: .module)
                }
                .accessibilityIdentifier("filter.allTags")
            }
            if filter.tags.count > 1 {
                Picker(selection: $filter.tagMatch) {
                    Text("Toutes les étiquettes", bundle: .module).tag(NoteFilter.TagMatch.all)
                    Text("Au moins une étiquette", bundle: .module).tag(NoteFilter.TagMatch.any)
                } label: {
                    Text("Les notes ont", bundle: .module)
                }
            }
        } header: {
            Text("Étiquettes", bundle: .module)
        }

        Section {
            Picker(selection: $filter.spaceId) {
                Text("Tous les dossiers", bundle: .module).tag(UUID?.none)
                ForEach(tree.flattened, id: \.space.id) { entry in
                    Text(verbatim: (entry.depth > 0 ? "   " : "") + entry.space.name).tag(UUID?.some(entry.space.id))
                }
                // Un dossier supprimé depuis reste choisi tant qu'on n'a pas changé : on le voit et on peut le retirer.
                if let id = filter.spaceId, tree.space(id: id) == nil {
                    Text("Dossier supprimé", bundle: .module).tag(UUID?.some(id))
                }
            } label: {
                Text("Dossier", bundle: .module)
            }
        } header: {
            Text("Rangement", bundle: .module)
        }

        Section {
            Toggle(isOn: $filter.pinnedOnly) { Text("Épinglées", bundle: .module) }
            Toggle(isOn: $filter.hasChecklist) { Text("Avec des cases à cocher", bundle: .module) }
            Toggle(isOn: $filter.hasImages) { Text("Avec des images", bundle: .module) }
            Toggle(isOn: $filter.hasTables) { Text("Avec des tableaux", bundle: .module) }
            Toggle(isOn: $filter.hasAttachments) { Text("Avec des pièces jointes", bundle: .module) }
        } header: {
            Text("Contenu", bundle: .module)
        }

        Section {
            windowPicker(Text("Modifiées", bundle: .module), selection: $filter.modified)
            windowPicker(Text("Créées", bundle: .module), selection: $filter.created)
        } header: {
            Text("Dates", bundle: .module)
        }
    }

    private func windowPicker(_ title: Text, selection: Binding<NoteFilter.Window?>) -> some View {
        Picker(selection: selection) {
            Text("À tout moment", bundle: .module).tag(NoteFilter.Window?.none)
            ForEach(NoteFilter.Window.allCases, id: \.self) { window in
                window.label.tag(NoteFilter.Window?.some(window))
            }
        } label: {
            title
        }
    }

    private func toggle(_ tag: String) {
        if let index = filter.tags.firstIndex(of: tag) {
            filter.tags.remove(at: index)
        } else {
            filter.tags.append(tag)
        }
    }
}

/// Une étiquette qu'on peut choisir ou retirer d'un toucher.
struct TagChip: View {
    let tag: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(NoteTags.display(tag))
                .font(.subheadline)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .foregroundStyle(isSelected ? Color.white : Color.accentColor)
                .background(isSelected ? Color.accentColor : Color.accentColor.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("tag.chip.\(tag)")
    }
}

/// Le filtre d'une liste de notes, dans une feuille.
struct NoteFilterSheet: View {
    @Binding var filter: NoteFilter
    let tags: [TagCount]
    let tree: SpaceTree
    /// Propose d'enregistrer le filtre en dossier intelligent. `nil` quand la liste est déjà un dossier intelligent.
    let saveAsSmartFolder: ((String) -> Void)?
    /// Dit si les dossiers intelligents sont ouverts à cet utilisateur (fonction Plus, décision D127). `nil` : toujours.
    var isSmartFolderUnlocked: (@MainActor @Sendable () async -> Bool)?
    /// Appelée après la fermeture de la feuille quand la fonction n'est pas ouverte : le parent montre l'écran d'abonnement.
    var onSmartFolderLocked: @MainActor () -> Void = {}

    @State private var askingName = false
    @State private var name = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                NoteFilterForm(filter: $filter, tags: tags, tree: tree)
                Section {
                    if !filter.isEmpty {
                        Button(role: .destructive) {
                            filter = NoteFilter()
                        } label: {
                            Text("Effacer les critères", bundle: .module)
                        }
                        .accessibilityIdentifier("filter.clear")
                    }
                    if saveAsSmartFolder != nil {
                        Button {
                            Task {
                                if await isSmartFolderUnlocked?() ?? true {
                                    askingName = true
                                } else {
                                    dismiss()
                                    onSmartFolderLocked()
                                }
                            }
                        } label: {
                            Text("Enregistrer comme dossier intelligent", bundle: .module)
                        }
                        .disabled(filter.isEmpty)
                        .accessibilityIdentifier("filter.save")
                    }
                }
            }
            .navigationTitle(Text("Filtrer", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    // La coche du système : les critères sont déjà appliqués (D133).
                    Button(role: .confirm) {
                        dismiss()
                    }
                    .accessibilityIdentifier("filter.done")
                }
            }
            .alert(Text("Nouveau dossier intelligent", bundle: .module), isPresented: $askingName) {
                TextField(text: $name) { Text("Nom", bundle: .module) }
                Button {
                    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty else { return }
                    saveAsSmartFolder?(trimmed)
                    dismiss()
                } label: {
                    Text("Enregistrer", bundle: .module)
                }
                Button(role: .cancel) {} label: { Text("Annuler", bundle: .module) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Création d'un dossier intelligent depuis la liste des dossiers : un nom et des critères.
struct SmartFolderCreationSheet: View {
    let services: AppServices
    let tags: [TagCount]
    let tree: SpaceTree

    @State private var name = ""
    @State private var filter = NoteFilter()
    @Environment(\.dismiss) private var dismiss

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !filter.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(text: $name) { Text("Nom", bundle: .module) }
                        .accessibilityIdentifier("smartfolder.name")
                } footer: {
                    Text("Ce dossier montre les notes qui répondent aux critères choisis, sans rien déplacer.", bundle: .module)
                }
                NoteFilterForm(filter: $filter, tags: tags, tree: tree)
            }
            .navigationTitle(Text("Dossier intelligent", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Annuler", bundle: .module) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        let folder = SmartFolder(name: name.trimmingCharacters(in: .whitespacesAndNewlines), filter: filter)
                        Task {
                            try? await services.smartFolders.save(folder)
                            dismiss()
                        }
                    } label: {
                        Text("Enregistrer", bundle: .module)
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("smartfolder.save")
                }
            }
        }
    }
}
