import MinglezyCore
import MinglezyUI
import SwiftUI

/// Une ligne de liste de notes, comme dans Notes (D135) : le titre, puis la date et le début du texte sur une ligne, et les
/// étiquettes.
struct NoteRow: View {
    let title: String
    let preview: String
    let date: Date
    let isPinned: Bool
    /// Faux dans une liste qui a déjà sa section « Épinglées » : l'épingle n'y dirait rien de plus.
    let showsPin: Bool
    let tags: [String]
    let isLocked: Bool
    let isShared: Bool

    init(note: Note) {
        let summary = NoteSummary(note: note)
        title = summary.title
        preview = summary.preview
        date = note.updatedAt
        isPinned = note.isFavorite
        showsPin = true
        tags = []
        isLocked = note.isLocked
        isShared = false
    }

    /// Une note vue dans une liste qui groupe les épinglées en tête. La date est celle du tri : modification ou création.
    init(item: NoteListItem, date: Date) {
        let summary = NoteSummary(title: item.title, plainText: item.preview)
        title = summary.title
        preview = summary.preview
        self.date = date
        isPinned = item.isFavorite
        showsPin = false
        tags = item.tags
        isLocked = item.isLocked
        isShared = item.isShared
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.headline)
                    .adaptiveLineLimit(1)
                if isLocked {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                }
                if isShared {
                    Image(systemName: "person.2.fill")
                        .font(.caption)
                        .foregroundStyle(.readableSecondary)
                }
                if isPinned && showsPin {
                    Image(systemName: "pin.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
            // La date, puis le début du texte, sur une seule ligne.
            Text(dateAndPreview)
                .font(.subheadline)
                .foregroundStyle(.readableSecondary)
                .adaptiveLineLimit(1, accessibility: 3)
            if !tags.isEmpty {
                Text(tags.map(NoteTags.display).joined(separator: " "))
                    .font(.caption)
                    .foregroundStyle(Color.accentColor)
                    .adaptiveLineLimit(1)
            }
        }
        .padding(.vertical, 2)
        // VoiceOver lit le titre, l'état, la date en entier et le début du texte, pas tout l'aperçu (D135).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// La date en couleur principale, puis le début du texte en gris.
    private var dateAndPreview: AttributedString {
        var line = AttributedString(NoteDateText.text(for: date))
        line.foregroundColor = .primary
        if !preview.isEmpty { line += AttributedString("  " + preview) }
        return line
    }

    private var accessibilityText: Text {
        var parts = [title]
        if isLocked { parts.append(String(localized: "Verrouillée", bundle: .module)) }
        if isShared { parts.append(String(localized: "Partagée", bundle: .module)) }
        if isPinned { parts.append(String(localized: "Épinglée", bundle: .module)) }
        parts.append(NoteDateText.spoken(for: date))
        if !preview.isEmpty { parts.append(NoteDateText.firstWords(of: preview)) }
        if !tags.isEmpty { parts.append(tags.map(NoteTags.display).joined(separator: " ")) }
        return Text(verbatim: parts.joined(separator: ", "))
    }
}

/// La date d'une note dans une liste, comme dans Notes : l'heure aujourd'hui, « Hier », le jour de la semaine dans les sept
/// derniers jours, puis la date courte.
enum NoteDateText {
    static func text(for date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
        if calendar.isDateInYesterday(date) { return String(localized: "Hier", bundle: .module) }
        if let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day,
            days < 7, days > 0
        {
            return date.formatted(.dateTime.weekday(.wide))
        }
        return date.formatted(date: .numeric, time: .omitted)
    }

    /// La date en toutes lettres pour VoiceOver : « 9 novembre 2026 à 17:42 ».
    static func spoken(for date: Date) -> String {
        date.formatted(date: .long, time: .shortened)
    }

    /// Les premiers mots d'un aperçu, pour que VoiceOver n'en lise pas des paragraphes.
    static func firstWords(of text: String, limit: Int = 80) -> String {
        guard text.count > limit else { return text }
        let cut = text.prefix(limit)
        return (cut.range(of: " ", options: .backwards).map { String(cut[..<$0.lowerBound]) } ?? String(cut)) + "…"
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
