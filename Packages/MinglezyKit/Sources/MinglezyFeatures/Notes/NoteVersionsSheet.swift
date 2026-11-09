import MinglezyCore
import MinglezyUI
import SwiftUI

/// L'historique des versions d'une note partagée (décision D129) : qui a écrit quoi, et quand, avec la possibilité de remettre
/// une version. L'historique est gardé sur cet iPhone, depuis que la note y est partagée.
struct NoteVersionsSheet: View {
    let noteId: UUID
    let services: AppServices
    /// Faux pour une note en lecture seule : on peut lire les versions, pas les remettre.
    let canRestore: Bool
    let onRestore: (NoteVersion) -> Void

    @State private var versions: [NoteVersion]?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(Text("Historique des versions", bundle: .module))
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: NoteVersion.self) { version in
                    NoteVersionDetail(version: version, isCurrent: version.id == versions?.first?.id, canRestore: canRestore) {
                        onRestore(version)
                        dismiss()
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        // La croix du système, comme dans les apps d'Apple (D133).
                        Button(role: .close) {
                            dismiss()
                        }
                        .accessibilityIdentifier("versions.done")
                    }
                }
        }
        .task {
            do {
                for try await list in services.notes.observeVersions(ofNote: noteId) { versions = list }
            } catch {}
        }
    }

    @ViewBuilder
    private var content: some View {
        if let versions {
            if versions.isEmpty {
                ContentUnavailableView {
                    Label {
                        Text("Pas encore de version", bundle: .module)
                    } icon: {
                        Image(systemName: "clock.badge.checkmark")
                    }
                } description: {
                    Text("Une version est gardée chaque fois que la note change.", bundle: .module)
                }
                .accessibilityIdentifier("versions.empty")
            } else {
                List {
                    Section {
                        ForEach(versions) { version in
                            NavigationLink(value: version) {
                                NoteVersionRow(version: version, isCurrent: version.id == versions.first?.id)
                            }
                            .accessibilityIdentifier("versions.row")
                        }
                    } footer: {
                        Text(
                            "Les versions sont gardées sur cet iPhone, depuis que la note y est partagée. Les changements d'une même personne à quelques minutes d'écart forment une seule version.",
                            bundle: .module
                        )
                    }
                }
                .accessibilityIdentifier("versions.list")
            }
        } else {
            ProgressView()
        }
    }
}

/// Une version dans la liste : qui, quand, et le début du texte.
private struct NoteVersionRow: View {
    let version: NoteVersion
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                NoteVersionAuthor(version: version).font(.subheadline.weight(.semibold))
                if isCurrent {
                    Text("Actuelle", bundle: .module)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.fill.secondary, in: .capsule)
                }
            }
            Text(version.savedAt.formatted(date: .abbreviated, time: .shortened))
                .font(.footnote)
                .foregroundStyle(.readableSecondary)
            let preview = version.plainText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !preview.isEmpty {
                Text(preview)
                    .font(.footnote)
                    .lineLimit(2)
                    .foregroundStyle(.readableSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Le nom de qui a écrit la version.
private struct NoteVersionAuthor: View {
    let version: NoteVersion

    var body: some View {
        if version.isStart {
            Text("Version de départ", bundle: .module)
        } else if version.personId == nil {
            Text("Toi", bundle: .module)
        } else {
            Text(version.personName ?? String(localized: "Quelqu'un", bundle: .module))
        }
    }
}

/// Une version ouverte : son titre et son texte, et le bouton pour la remettre.
private struct NoteVersionDetail: View {
    let version: NoteVersion
    let isCurrent: Bool
    let canRestore: Bool
    let onRestore: () -> Void
    @State private var confirms = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    NoteVersionAuthor(version: version)
                    Text(version.savedAt.formatted(date: .abbreviated, time: .shortened))
                }
                .font(.footnote)
                .foregroundStyle(.readableSecondary)
                if !version.title.isEmpty {
                    Text(version.title).font(.title2.bold())
                }
                Text(version.plainText)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("versions.text")
            }
            .padding(16)
        }
        .toolbar {
            if canRestore, !isCurrent {
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        confirms = true
                    } label: {
                        Text("Remettre cette version", bundle: .module)
                    }
                    .accessibilityIdentifier("versions.restore")
                }
            }
        }
        .confirmationDialog(
            Text("Remettre cette version ?", bundle: .module),
            isPresented: $confirms,
            titleVisibility: .visible
        ) {
            Button {
                onRestore()
            } label: {
                Text("Remettre cette version", bundle: .module)
            }
            .accessibilityIdentifier("versions.confirmRestore")
            Button(role: .cancel) {} label: { Text("Annuler", bundle: .module) }
        } message: {
            Text(
                "La note reprend ce contenu pour toutes les personnes du partage. Ce qu'elle contient maintenant reste dans l'historique.",
                bundle: .module
            )
        }
    }
}
