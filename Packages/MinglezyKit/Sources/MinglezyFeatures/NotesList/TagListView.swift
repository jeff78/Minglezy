import MinglezyCore
import MinglezyUI
import SwiftUI

/// Toutes les étiquettes, avec une recherche et le nombre de notes de chacune (décision D82). Sert de deux façons :
/// pour ouvrir les notes d'une étiquette (`selection` vaut `nil`), ou pour en cocher plusieurs dans un filtre.
struct TagListView: View {
    let tags: [TagCount]
    /// Les étiquettes cochées, quand on choisit pour un filtre.
    var selection: Binding<[String]>?
    /// Ce que fait un toucher quand on n'est pas en train de choisir.
    var onOpen: ((String) -> Void)?

    @State private var search = ""
    @State private var sortsByName = false

    private var shown: [TagCount] {
        var result = search.isEmpty ? tags : tags.filter { $0.tag.localizedStandardContains(search.trimmingCharacters(in: CharacterSet(charactersIn: "# "))) }
        if sortsByName { result.sort { $0.tag.localizedStandardCompare($1.tag) == .orderedAscending } }
        return result
    }

    var body: some View {
        List {
            ForEach(shown) { entry in
                Button {
                    tap(entry.tag)
                } label: {
                    HStack {
                        Text(NoteTags.display(entry.tag))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(entry.count, format: .number)
                            .foregroundStyle(.readableSecondary)
                        if let selection {
                            Image(systemName: selection.wrappedValue.contains(entry.tag) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selection.wrappedValue.contains(entry.tag) ? Color.accentColor : Color.secondary)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(selection?.wrappedValue.contains(entry.tag) == true ? .isSelected : [])
                .accessibilityIdentifier("tag.row.\(entry.tag)")
            }
        }
        .overlay {
            if !search.isEmpty, shown.isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Chercher une étiquette", bundle: .module))
        .navigationTitle(Text("Étiquettes", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker(selection: $sortsByName) {
                        Text("Les plus utilisées", bundle: .module).tag(false)
                        Text("De A à Z", bundle: .module).tag(true)
                    } label: {
                        Text("Trier par", bundle: .module)
                    }
                } label: {
                    Label {
                        Text("Trier", bundle: .module)
                    } icon: {
                        Image(systemName: "arrow.up.arrow.down.circle")
                    }
                }
                .accessibilityIdentifier("tags.sort")
            }
        }
    }

    private func tap(_ tag: String) {
        if let selection {
            if let index = selection.wrappedValue.firstIndex(of: tag) {
                selection.wrappedValue.remove(at: index)
            } else {
                selection.wrappedValue.append(tag)
            }
        } else {
            onOpen?(tag)
        }
    }
}
