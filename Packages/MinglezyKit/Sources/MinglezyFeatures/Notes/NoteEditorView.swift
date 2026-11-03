import MinglezyCore
import MinglezyEditor
import PhotosUI
import SwiftUI
import UIKit

/// Écran d'édition d'une note : un titre, puis le contenu riche.
public struct NoteEditorView: View {
    @State private var model: NoteEditorModel
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    private let services: AppServices
    private let autofocus: Bool

    /// - Parameters:
    ///   - isNew: la note n'existe pas encore en base, elle y entre dès qu'on y écrit quelque chose.
    ///   - autofocus: ouvre le clavier dans le contenu dès l'affichage.
    public init(note: Note, services: AppServices, isNew: Bool = false, autofocus: Bool = false) {
        _model = State(initialValue: NoteEditorModel(note: note, notes: services.notes, isNew: isNew))
        self.services = services
        self.autofocus = autofocus
    }

    public var body: some View {
        VStack(spacing: 0) {
            TextField(
                "",
                text: Binding(get: { model.title }, set: { model.title = $0 }),
                prompt: Text("Titre", bundle: .module)
            )
            .font(.title2.bold())
            .submitLabel(.next)
            .onSubmit { model.controller.focus() }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 4)
            .accessibilityIdentifier("note.title")

            ZStack(alignment: .topLeading) {
                BlockEditor(blocks: model.blocks, controller: model.controller, autofocus: autofocus) { id in
                    services.attachments.data(for: id).flatMap(UIImage.init(data:))
                }
                if model.controller.isEmpty {
                    Text("Commence à écrire", bundle: .module)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) {
                        Task {
                            await model.delete()
                            dismiss()
                        }
                    } label: {
                        Label {
                            Text("Supprimer la note", bundle: .module)
                        } icon: {
                            Image(systemName: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel(Text("Plus d'actions", bundle: .module))
            }
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await addPhoto(item) }
        }
        .onAppear {
            model.controller.onRequestImage = { showPhotoPicker = true }
        }
        .onDisappear {
            model.captureContent()
            Task { await model.finish() }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase != .active else { return }
            model.captureContent()
            Task { await model.flush() }
        }
    }

    private func addPhoto(_ item: PhotosPickerItem) async {
        defer { photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self),
            let id = await model.addImage(data),
            let stored = services.attachments.data(for: id),
            let image = UIImage(data: stored)
        else { return }
        model.controller.insertImage(id: id, image: image)
    }
}

/// Écran de création : une note vide avec le clavier ouvert, présentée par-dessus l'app.
public struct NewNoteScreen: View {
    @Environment(\.dismiss) private var dismiss
    private let note: Note
    private let services: AppServices

    public init(note: Note, services: AppServices) {
        self.note = note
        self.services = services
    }

    public var body: some View {
        NavigationStack {
            NoteEditorView(note: note, services: services, isNew: true, autofocus: true)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button {
                            dismiss()
                        } label: {
                            Text("Terminé", bundle: .module)
                        }
                    }
                }
        }
    }
}
