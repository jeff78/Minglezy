import CoreTransferable
import MinglezyCore
import MinglezyUI
import SwiftUI

/// Ce qu'on porte avec le doigt quand on glisse un élément de la liste : son identifiant, rien d'autre (D107).
struct ChecklistDragItem: Codable, Transferable {
    let id: UUID

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .json)
    }
}

/// La liste d'éléments d'une tâche dans son éditeur (D65) : on coche, on corrige, on glisse pour retirer,
/// on les range avec la poignée à droite de chaque ligne (D107), et la ligne du bas ajoute l'élément suivant sans fermer le clavier.
struct TaskChecklistSection: View {
    @Bindable var model: TaskEditorModel

    @State private var newItem = ""
    @FocusState private var addFocused: Bool

    var body: some View {
        Section {
            ForEach($model.checklist) { $item in
                HStack(spacing: 12) {
                    Button {
                        item.isDone.toggle()
                    } label: {
                        Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(item.isDone ? Color.accentColor : Color.secondary)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        item.isDone ? Text("Rouvrir l'élément", bundle: .module) : Text("Terminer l'élément", bundle: .module)
                    )
                    TextField("", text: $item.title, axis: .vertical)
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? .secondary : .primary)
                        .accessibilityIdentifier("task.checklist.item")
                    handle(for: item)
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        model.removeChecklistItem(item.id)
                    } label: {
                        Label {
                            Text("Retirer", bundle: .module)
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
            .onMove { source, destination in
                model.moveChecklistItems(from: source, to: destination)
            }
            .dropDestination(for: ChecklistDragItem.self) { items, destination in
                guard let item = items.first else { return }
                model.dropChecklistItem(item.id, at: destination)
            }
            HStack(spacing: 12) {
                Image(systemName: "plus.circle")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityHidden(true)
                TextField(text: $newItem) {
                    Text("Ajouter un élément", bundle: .module)
                }
                .focused($addFocused)
                .submitLabel(.next)
                .onSubmit(add)
                .accessibilityIdentifier("task.checklist.add")
            }
        } header: {
            header
        }
    }

    /// La poignée de déplacement. Un appui long sur le texte sert à placer le curseur, c'est pourquoi on glisse par la poignée.
    private func handle(for item: ChecklistItem) -> some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(.readableSecondary)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .draggable(ChecklistDragItem(id: item.id)) {
                Text(item.title)
                    .padding(8)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
            .accessibilityLabel(Text("Déplacer l'élément", bundle: .module))
            .accessibilityIdentifier("task.checklist.handle")
    }

    @ViewBuilder
    private var header: some View {
        let progress = model.checklist.progress
        if progress.total > 0 {
            Text("Liste, \(progress.done) sur \(progress.total)", bundle: .module)
        } else {
            Text("Liste", bundle: .module)
        }
    }

    private func add() {
        // Une ligne vide ferme le clavier : c'est la façon de finir la liste.
        model.addChecklistItem(newItem)
        newItem = ""
        if !model.checklist.isEmpty { addFocused = true }
    }
}
