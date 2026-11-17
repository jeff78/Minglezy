import MinglezyCore
import SwiftUI

extension NoteEditorContent {
    /// Les titres des notes visées par les liens du texte, pour qu'ils les suivent (décision D119). Une note introuvable est grisée.
    func refreshNoteLinks() async {
        let ids = model.controller.noteLinkIds()
        guard !ids.isEmpty else { return }
        guard let states = try? await services.notes.linkStates(ids: ids) else { return }
        model.controller.setNoteLinkStates(states)
    }

    /// Un toucher sur un lien : la note s'ouvre à la suite de celle-ci. Une note verrouillée demande son mot de passe comme d'habitude.
    func openLinkedNote(id: UUID) {
        Task {
            if let note = try? await services.notes.note(id: id), note.deletedAt == nil {
                // La note qu'on quitte est enregistrée avant d'ouvrir l'autre : le lien vers elle y trouvera son titre à jour.
                // La frappe des dernières 0,5 s n'est pas encore dans le modèle : sans cette capture, elle serait perdue (D147).
                model.captureContent()
                await model.flush()
                openedLinkedNote = note
            } else {
                showsMissingLinkedNote = true
            }
        }
    }

    /// Propose « Transcription » dans le menu des sons, sauf pour une note verrouillée : le texte irait en clair dans la base (décision D119).
    func updateTranscriptionMenu() {
        model.controller.onTranscribeAttachment =
            model.isLocked
            ? nil
            : { block in
                guard let id = block.attachmentId else { return }
                transcriptSession = TranscriptSession(attachmentId: id, name: block.text)
            }
    }

    /// Propose « Renommer » dans le menu des sons, sauf dans une note en lecture seule.
    func updateRenameMenu() {
        model.controller.onRenameAttachment =
            isReadOnly
            ? nil
            : { block in
                guard let id = block.attachmentId else { return }
                renamedAudioId = id
                renameText = block.text
                showsRenamePrompt = true
            }
    }

    /// Donne à l'enregistrement le nom saisi. Un nom vide laisse l'ancien.
    func renameAudio() {
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let id = renamedAudioId, !name.isEmpty else { return }
        renamedAudioId = nil
        model.controller.renameAttachment(id: id, to: name)
        model.markDirty()
    }

    /// Le bouton « Graphique » du menu des pièces jointes : écrire une fonction et la voir tracée (décision D119).
    /// Créer un graphique est une fonction de Minglezy Plus (décision D129). Un graphique déjà dans la note reste visible sans abonnement.
    var graphButton: some View {
        Button {
            plusGate.perform(.graphs, entitlements: services.entitlements) { graphSession = GraphSession(blockId: nil, text: "") }
        } label: {
            plusGate.menuLabel(Text("Graphique", bundle: .module), symbol: "chart.xyaxis.line", for: .graphs)
        }
        .accessibilityIdentifier("note.attach.graph")
    }

    /// Le bouton « Calculs » du menu des pièces jointes : rappelle comment écrire un calcul et une équation (décision D181).
    /// L'aide est gratuite, même si écrire un nouveau résultat demande Minglezy Plus (décision D129).
    var calculationHelpButton: some View {
        Button {
            showsCalculationHelp = true
        } label: {
            Label {
                Text("Calculs", bundle: .module)
            } icon: {
                Image(systemName: "function")
            }
        }
        .accessibilityIdentifier("note.attach.calculationHelp")
    }

    /// Le bouton « Lien vers une note » du menu des pièces jointes.
    var noteLinkButton: some View {
        Button {
            showsNoteLinkPicker = true
        } label: {
            Label {
                Text("Lien vers une note", bundle: .module)
            } icon: {
                Image(systemName: "arrow.turn.down.right")
            }
        }
        .accessibilityIdentifier("note.attach.noteLink")
    }
}

/// Les notes qu'on peut lier, proposées quand on tape « >> » : une recherche par titre, les plus récentes d'abord.
struct NoteLinkPicker: View {
    let services: AppServices
    /// La note qu'on écrit : elle ne se lie pas à elle-même.
    let excluding: UUID
    let onPick: (NoteLinkCandidate) -> Void
    @State private var query = ""
    @State private var candidates: [NoteLinkCandidate] = []
    @State private var hasLoaded = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(candidates) { candidate in
                    Button {
                        onPick(candidate)
                        dismiss()
                    } label: {
                        Label {
                            Text(candidate.title).foregroundStyle(.primary)
                        } icon: {
                            Image(systemName: "note.text")
                        }
                    }
                    .accessibilityIdentifier("notelink.\(candidate.title)")
                }
                if hasLoaded, candidates.isEmpty {
                    Text("Aucune note ne correspond.", bundle: .module)
                        .foregroundStyle(.readableSecondary)
                        .accessibilityIdentifier("notelink.empty")
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Chercher une note", bundle: .module))
            .navigationTitle(Text("Lier à une note", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("Annuler", bundle: .module)
                    }
                    .accessibilityIdentifier("notelink.cancel")
                }
            }
        }
        .task(id: query) {
            candidates = (try? await services.notes.linkCandidates(matching: query, excluding: excluding)) ?? []
            hasLoaded = true
        }
        .presentationDetents([.medium, .large])
    }
}

/// Ce que les liens entre notes présentent : le choix de la note, la note ouverte par un lien, et l'avertissement d'un lien cassé.
struct NoteLinkPresentations: ViewModifier {
    let services: AppServices
    let model: NoteEditorModel
    @Binding var showsPicker: Bool
    @Binding var opened: Note?
    @Binding var showsMissing: Bool

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showsPicker, onDismiss: { model.controller.focus() }) {
                NoteLinkPicker(services: services, excluding: model.noteId) { candidate in
                    model.controller.insertNoteLink(id: candidate.id, title: candidate.title)
                }
            }
            .navigationDestination(item: $opened) { linked in
                NoteEditorView(note: linked, services: services)
            }
            .alert(Text("Note introuvable", bundle: .module), isPresented: $showsMissing) {
                Button {} label: { Text("OK", bundle: .module) }
            } message: {
                Text("Cette note a été supprimée, ou elle n'est pas sur cet iPhone.", bundle: .module)
            }
    }
}
