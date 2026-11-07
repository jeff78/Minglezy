import MinglezyCore
import MinglezyUI
import SwiftUI

/// Une ligne de liste de notes : titre, début du texte et date.
struct NoteRow: View {
    let title: String
    let preview: String
    let date: Date
    let isPinned: Bool
    let tags: [String]
    let isLocked: Bool
    let isShared: Bool

    init(note: Note) {
        let summary = NoteSummary(note: note)
        title = summary.title
        preview = summary.preview
        date = note.updatedAt
        isPinned = note.isFavorite
        tags = []
        isLocked = note.isLocked
        isShared = false
    }

    /// Une note vue dans une liste. La date est celle du tri : modification ou création.
    init(item: NoteListItem, date: Date) {
        let summary = NoteSummary(title: item.title, plainText: item.preview)
        title = summary.title
        preview = summary.preview
        self.date = date
        isPinned = item.isFavorite
        tags = item.tags
        isLocked = item.isLocked
        isShared = item.isShared
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.headline)
                    .adaptiveLineLimit(1)
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                        .accessibilityLabel(Text("Verrouillée", bundle: .module))
                }
                if isShared {
                    Image(systemName: "person.2.fill")
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                        .accessibilityLabel(Text("Partagée", bundle: .module))
                }
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .accessibilityLabel(Text("Épinglée", bundle: .module))
                }
            }
            if !preview.isEmpty {
                Text(preview)
                    .font(.subheadline)
                    .foregroundStyle(.readableSecondary)
                    .adaptiveLineLimit(2)
            }
            if !tags.isEmpty {
                Text(tags.map(NoteTags.display).joined(separator: " "))
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .adaptiveLineLimit(1)
            }
            Text(date, format: .relative(presentation: .named))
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
        self.init(title: note.title, plainText: note.plainText)
    }

    /// `plainText` peut n'être que le début du texte de la note.
    init(title noteTitle: String, plainText: String) {
        let lines = plainText
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let ownTitle = noteTitle.trimmingCharacters(in: .whitespacesAndNewlines)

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
