import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI
import UIKit

/// Suit les pièces jointes de toutes les notes, pour les retrouver par rubrique (décision D92).
@MainActor
@Observable
final class AttachmentLibrary {
    private(set) var entries: [AttachmentEntry] = []

    func observe(_ repository: NoteRepository) async {
        do {
            for try await entries in repository.observeAttachmentEntries() {
                self.entries = entries
            }
        } catch {}
    }

    func entries(in group: AttachmentGroup) -> [AttachmentEntry] {
        entries.filter { $0.group == group }
    }

    /// Les rubriques qui ont au moins une pièce jointe, avec leur nombre.
    var groups: [(group: AttachmentGroup, count: Int)] {
        AttachmentGroup.allCases.compactMap { group in
            let count = entries(in: group).count
            return count > 0 ? (group, count) : nil
        }
    }
}

extension AttachmentGroup {
    var title: Text {
        switch self {
        case .media: Text("Photos et vidéos", bundle: .module)
        case .drawings: Text("Dessins", bundle: .module)
        case .documents: Text("Documents", bundle: .module)
        case .audio: Text("Sons", bundle: .module)
        case .links: Text("Liens", bundle: .module)
        case .places: Text("Lieux", bundle: .module)
        }
    }

    var symbol: String {
        switch self {
        case .media: "photo.on.rectangle"
        case .drawings: "scribble"
        case .documents: "doc"
        case .audio: "waveform"
        case .links: "link"
        case .places: "mappin.and.ellipse"
        }
    }

    /// Les images et les dessins se parcourent en vignettes, le reste en lignes.
    var isVisual: Bool { self == .media || self == .drawings }
}

extension AttachmentEntry {
    /// Le bloc de note que cette pièce jointe représente, pour réutiliser les aperçus de l'éditeur.
    var block: NoteBlock {
        NoteBlock(kind: kind, text: name, attachmentId: attachmentId, url: url)
    }
}

/// La liste des pièces jointes d'une rubrique : des vignettes pour les photos et les dessins, des lignes pour le reste.
/// Un toucher ouvre la note qui la contient.
struct AttachmentGroupView: View {
    let group: AttachmentGroup
    let library: AttachmentLibrary
    let services: AppServices

    private var entries: [AttachmentEntry] { library.entries(in: group) }

    var body: some View {
        Group {
            if entries.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Aucune pièce jointe", bundle: .module)
                    } icon: {
                        Image(systemName: group.symbol)
                    }
                }
            } else if group.isVisual {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                        ForEach(entries) { entry in
                            NavigationLink(value: NoteRoute(id: entry.noteId)) {
                                AttachmentTile(entry: entry, services: services)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("attachment.\(entry.id)")
                        }
                    }
                }
            } else {
                List(entries) { entry in
                    NavigationLink(value: NoteRoute(id: entry.noteId)) {
                        AttachmentRow(entry: entry, services: services)
                    }
                    .accessibilityIdentifier("attachment.\(entry.id)")
                }
            }
        }
        .navigationTitle(group.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Une vignette carrée : l'image, une image de la vidéo ou le dessin.
private struct AttachmentTile: View {
    let entry: AttachmentEntry
    let services: AppServices
    @State private var image: UIImage?

    var body: some View {
        (entry.kind == .drawing ? Color(.systemBackground) : Color.secondary.opacity(0.12))
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let attachmentId = entry.attachmentId, entry.kind == .image {
                    NoteThumbnail(imageId: attachmentId, attachments: services.attachments)
                } else if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                } else {
                    Image(systemName: entry.kind == .video ? "video" : "scribble")
                        .font(.title2)
                        .foregroundStyle(.readableSecondary)
                }
            }
            .overlay(alignment: .bottomLeading) {
                if entry.kind == .video {
                    Image(systemName: "play.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .shadow(radius: 2)
                        .padding(6)
                }
            }
            .overlay {
                if entry.kind == .drawing { Rectangle().stroke(Color(uiColor: .separator), lineWidth: 0.5) }
            }
            .clipped()
            .task(id: entry.id) {
                guard entry.kind != .image else { return }
                image = await AttachmentThumbnails.thumbnail(for: entry.block, store: services.attachments)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
    }

    private var label: String {
        let kind =
            switch entry.kind {
            case .video: String(localized: "Vidéo", bundle: .module)
            case .drawing: String(localized: "Dessin", bundle: .module)
            default: String(localized: "Photo", bundle: .module)
            }
        guard let title = entry.noteTitle else { return kind }
        return String(format: String(localized: "%@, dans la note %@", bundle: .module), kind, title)
    }
}

/// Une ligne : le nom de la pièce jointe et la note où elle se trouve.
private struct AttachmentRow: View {
    let entry: AttachmentEntry
    let services: AppServices

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: entry.group.symbol)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .adaptiveLineLimit(1)
                if let noteTitle = entry.noteTitle {
                    Text(noteTitle)
                        .font(.subheadline)
                        .foregroundStyle(.readableSecondary)
                        .adaptiveLineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        if !entry.name.isEmpty { return entry.name }
        if entry.kind == .link, let url = entry.block.linkURL { return LinkAddress.displayHost(of: url) }
        switch entry.kind {
        case .audio: return String(localized: "Enregistrement", bundle: .module)
        case .place: return String(localized: "Lieu", bundle: .module)
        case .link: return entry.url ?? String(localized: "Lien", bundle: .module)
        default: return String(localized: "Fichier", bundle: .module)
        }
    }
}
