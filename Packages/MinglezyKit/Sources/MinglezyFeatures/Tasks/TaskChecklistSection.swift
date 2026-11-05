import MinglezyCore
import MinglezyUI
import SwiftUI

/// La liste d'éléments d'une tâche dans son éditeur (D65) : on coche, on corrige, on glisse pour retirer,
/// et la ligne du bas ajoute l'élément suivant sans fermer le clavier.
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
