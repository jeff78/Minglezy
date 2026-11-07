import MinglezyCore
import MinglezyUI
import SwiftUI

/// Une note en vignette, pour la galerie : sa première image, ou le début de son texte, puis son titre et sa date.
struct NoteCard: View {
    let item: NoteListItem
    let date: Date
    let attachments: AttachmentStore

    var body: some View {
        let summary = NoteSummary(title: item.title, plainText: item.preview)
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                if let imageId = item.firstImageId {
                    NoteThumbnail(imageId: imageId, attachments: attachments)
                } else if item.isLocked {
                    Color.secondary.opacity(0.1)
                    Image(systemName: "lock.fill")
                        .font(.title)
                        .foregroundStyle(.readableSecondary)
                        .accessibilityHidden(true)
                } else {
                    Color.secondary.opacity(0.1)
                    Text(excerpt(summary: summary))
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                        .padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .frame(height: 130)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .topLeading) {
                if item.isShared {
                    Image(systemName: "person.2.fill")
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                        .padding(6)
                        .background(.thinMaterial, in: Circle())
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) {
                if item.isFavorite {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .padding(6)
                        .background(.thinMaterial, in: Circle())
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
            Text(summary.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .adaptiveLineLimit(2)
            Text(date, format: .relative(presentation: .named))
                .font(.caption)
                .foregroundStyle(.readableSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(summary.title))
        .accessibilityValue(
            item.isLocked
                ? Text("Verrouillée", bundle: .module)
                : item.isShared ? Text("Partagée", bundle: .module) : item.isFavorite ? Text("Épinglée", bundle: .module) : Text(""))
    }

    /// Le début du texte, une ligne du texte par ligne de la vignette. Le titre n'y est pas répété quand il est la première ligne.
    private func excerpt(summary: NoteSummary) -> String {
        var lines = item.preview
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if item.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !lines.isEmpty { lines.removeFirst() }
        return lines.isEmpty ? summary.title : lines.joined(separator: "\n")
    }
}
