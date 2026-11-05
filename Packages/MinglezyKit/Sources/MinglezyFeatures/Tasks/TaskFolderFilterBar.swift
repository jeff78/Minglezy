import MinglezyCore
import MinglezyUI
import SwiftUI

/// Le filtre par dossier sous le titre des tâches : une liste déroulante qui montre le choix en cours (D70). C'est la
/// première ligne de la liste, il défile avec elle (D72).
///
/// Elle propose « Toutes », « Sans dossier » et chaque dossier qui a des tâches ouvertes, un sous-dossier se lisant
/// « Dossier › Sous-dossier ». Avec beaucoup de dossiers, un premier choix, en haut pour rester à portée, ouvre la feuille de recherche (D67).
struct TaskFolderFilterBar: View {
    let chips: TaskFolderChips
    @Binding var selection: TaskFolderFilter
    @State private var showsPicker = false

    /// La hauteur visible du bouton. La zone tactile fait quand même 44 points.
    private static let buttonHeight: CGFloat = 30
    /// Au-delà, la liste est longue : on propose aussi la recherche par nom.
    private static let searchThreshold = 8

    var body: some View {
        HStack {
            menu
            Spacer(minLength: 0)
        }
        // Pas de marge sur les côtés : la liste qui le porte a déjà la sienne, et le bouton s'aligne sur ses cartes.
        // Sans `.contain`, l'identifiant du conteneur remplacerait celui du bouton.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tasks.filters")
        .sheet(isPresented: $showsPicker) {
            TaskFolderPickerSheet(chips: chips, selection: $selection)
        }
    }

    private var menu: some View {
        Menu {
            if chips.entries.count > Self.searchThreshold {
                Button {
                    showsPicker = true
                } label: {
                    Label {
                        Text("Chercher un dossier", bundle: .module)
                    } icon: {
                        Image(systemName: "magnifyingglass")
                    }
                }
                .accessibilityIdentifier("tasks.filter.search")
                Divider()
            }
            Picker(selection: $selection) {
                Text("Toutes", bundle: .module)
                    .tag(TaskFolderFilter.all)
                    .accessibilityIdentifier("tasks.filter.all")
                if chips.hasUnfiled {
                    Text("Sans dossier", bundle: .module)
                        .tag(TaskFolderFilter.unfiled)
                        .accessibilityIdentifier("tasks.filter.unfiled")
                }
                ForEach(items, id: \.space.id) { item in
                    Text(item.title)
                        .tag(TaskFolderFilter.space(item.space.id))
                        .accessibilityIdentifier("tasks.filter.\(item.space.name)")
                }
            } label: {
                Text("Filtrer par dossier", bundle: .module)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 6) {
                currentTitle
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(isFiltering ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .frame(height: Self.buttonHeight)
            .background(isFiltering ? Color.accentColor : Color(.secondarySystemFill), in: Capsule())
            // Le texte grandit avec les réglages de l'iPhone, mais pas au point de faire déborder la barre.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // Le bouton est plus bas que la zone tactile, qui reste d'au moins 44 points.
            .frame(minHeight: Metrics.minimumTapTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Filtrer par dossier", bundle: .module))
        .accessibilityValue(currentTitle)
        .accessibilityIdentifier("tasks.filter.menu")
    }

    private var isFiltering: Bool { selection != .all }

    /// Le nom du choix en cours, tel qu'il s'affiche sur le bouton.
    private var currentTitle: Text {
        switch selection {
        case .all: Text("Toutes", bundle: .module)
        case .unfiled: Text("Sans dossier", bundle: .module)
        case .space(let id):
            Text(items.first { $0.space.id == id }?.title ?? "")
        }
    }

    private struct Item {
        let space: Space
        let title: String
    }

    /// Les dossiers à choisir, dans l'ordre de l'arbre. Un sous-dossier porte le nom de son dossier.
    private var items: [Item] {
        var parentName = ""
        return chips.entries.map { entry in
            if entry.depth == 0 {
                parentName = entry.space.name
                return Item(space: entry.space, title: entry.space.name)
            }
            return Item(space: entry.space, title: "\(parentName) › \(entry.space.name)")
        }
    }
}
