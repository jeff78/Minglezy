import MinglezyCore
import MinglezyUI
import SwiftUI

/// Une ligne de liste de notes : titre, début du texte et date.
struct NoteRow: View {
    let note: Note

    var body: some View {
        let summary = NoteSummary(note: note)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(summary.title)
                    .font(.headline)
                    .adaptiveLineLimit(1)
                if note.isFavorite {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityLabel(Text("Épinglée", bundle: .module))
                }
            }
            if !summary.preview.isEmpty {
                Text(summary.preview)
                    .font(.subheadline)
                    .foregroundStyle(.readableSecondary)
                    .adaptiveLineLimit(2)
            }
            Text(note.updatedAt, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(.readableSecondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Titre et aperçu affichés pour une note. Sans titre, la première ligne du texte en tient lieu.
struct NoteSummary: Equatable {
    let title: String
    let preview: String

    init(note: Note) {
        let lines = note.plainText
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let ownTitle = note.title.trimmingCharacters(in: .whitespacesAndNewlines)

        if !ownTitle.isEmpty {
            title = ownTitle
            preview = lines.joined(separator: " ")
        } else if let first = lines.first {
            title = first
            preview = lines.dropFirst().joined(separator: " ")
        } else {
            title = String(localized: "Note sans titre", bundle: .module)
            preview = ""
        }
    }
}
