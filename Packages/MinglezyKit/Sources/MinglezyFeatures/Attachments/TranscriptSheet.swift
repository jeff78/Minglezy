import MinglezyCore
import MinglezyUI
import Observation
import SwiftUI

/// Le son dont on affiche la transcription (décision D119). `startsAutomatically` : le son vient d'être enregistré avec « Transcrire ensuite ».
struct TranscriptSession: Identifiable, Equatable {
    let id = UUID()
    let attachmentId: UUID
    let name: String
    var startsAutomatically = false
}

/// L'état d'une transcription : chercher le texte déjà gardé, télécharger la langue, transcrire sur l'appareil, garder le texte.
@MainActor
@Observable
final class TranscriptModel {
    enum Phase: Equatable {
        case loading
        case empty
        case downloading(Double)
        case transcribing
        case done(String)
        /// Cet iPhone ou cette langue n'est pas pris en charge.
        case unavailable
        case failed
        /// Le fichier son n'est pas sur cet iPhone.
        case missingFile
    }

    private(set) var phase: Phase = .loading
    private(set) var locales: [Locale] = []
    var locale: Locale {
        didSet { UserDefaults.standard.set(locale.identifier, forKey: Self.localeKey) }
    }

    static let localeKey = "transcriptionLanguage"

    @ObservationIgnored private let services: AppServices
    @ObservationIgnored private let attachmentId: UUID
    @ObservationIgnored private var work: Task<Void, Never>?

    init(services: AppServices, attachmentId: UUID) {
        self.services = services
        self.attachmentId = attachmentId
        // La langue de la dernière transcription, sinon celle de l'iPhone.
        let saved = UserDefaults.standard.string(forKey: Self.localeKey)
        locale = saved.map(Locale.init(identifier:)) ?? Locale.current
    }

    /// Cherche le texte déjà gardé et les langues prises en charge.
    func load() async {
        locales = await services.transcriber.supportedLocales()
            .sorted { Self.name(of: $0) < Self.name(of: $1) }
        if let text = try? await services.notes.transcript(attachmentId: attachmentId) {
            phase = .done(text)
        } else if !services.attachments.fileExists(id: attachmentId) {
            phase = .missingFile
        } else {
            phase = .empty
        }
    }

    static func name(of locale: Locale) -> String {
        Locale.current.localizedString(forIdentifier: locale.identifier)?.capitalizedFirst ?? locale.identifier
    }

    /// Lance la transcription, en téléchargeant d'abord le modèle de la langue s'il manque. Sans effet si elle est déjà en cours.
    func start() {
        guard work == nil else { return }
        guard services.attachments.fileExists(id: attachmentId) else {
            phase = .missingFile
            return
        }
        let locale = locale
        work = Task { [services, attachmentId] in
            defer { work = nil }
            do {
                switch await services.transcriber.availability(for: locale) {
                case .unsupported:
                    phase = .unavailable
                    return
                case .needsDownload:
                    phase = .downloading(0)
                    try await services.transcriber.prepare(locale: locale) { fraction in
                        Task { @MainActor in
                            if case .downloading = self.phase { self.phase = .downloading(fraction) }
                        }
                    }
                case .ready:
                    break
                }
                phase = .transcribing
                let file = services.attachments.fileURL(for: attachmentId)
                let text = try await services.transcriber.transcribe(fileAt: file, locale: locale)
                try Task.checkCancellation()
                try await services.notes.saveTranscript(text, attachmentId: attachmentId)
                phase = .done(text.trimmingCharacters(in: .whitespacesAndNewlines))
            } catch is CancellationError {
                phase = .empty
            } catch TranscriptionError.unsupportedLanguage {
                phase = .unavailable
            } catch {
                phase = .failed
            }
        }
    }

    func cancel() {
        work?.cancel()
    }

    func delete() {
        Task {
            try? await services.notes.deleteTranscript(attachmentId: attachmentId)
            phase = .empty
        }
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// La transcription d'un son : la lancer, la lire, l'insérer dans la note ou la copier.
///
/// Transcrire est une fonction de Minglezy Plus (décision D129). Lire une transcription déjà faite, la copier, l'insérer dans la note
/// et l'effacer restent libres, et la recherche la trouve toujours.
struct TranscriptSheet: View {
    let session: TranscriptSession
    private let services: AppServices
    @State private var plusGate = PlusGate()
    /// On peut écrire dans la note : l'insertion est proposée. Faux pour une note en lecture seule.
    let canInsert: Bool
    /// Insère ces lignes dans la note, juste après le son.
    let onInsert: ([String]) -> Void
    @State private var model: TranscriptModel
    @Environment(\.dismiss) private var dismiss

    init(session: TranscriptSession, services: AppServices, canInsert: Bool, onInsert: @escaping ([String]) -> Void) {
        self.session = session
        self.services = services
        self.canInsert = canInsert
        self.onInsert = onInsert
        _model = State(initialValue: TranscriptModel(services: services, attachmentId: session.attachmentId))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    languagePicker
                } footer: {
                    Text("La transcription se fait sur ton iPhone. Rien n'est envoyé nulle part.", bundle: .module)
                }
                Section { content }
            }
            .navigationTitle(Text("Transcription", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    // La croix du système, comme dans les apps d'Apple (D133).
                    Button(role: .close) {
                        model.cancel()
                        dismiss()
                    }
                    .accessibilityIdentifier("transcript.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .plusGated(by: plusGate, services: services)
        .task {
            await model.load()
            // « Transcrire ensuite » est un geste de l'utilisateur : sans Plus, l'écran d'abonnement s'ouvre à sa place.
            if session.startsAutomatically, model.phase == .empty { startTranscription() }
        }
        .onDisappear { model.cancel() }
    }

    @ViewBuilder
    private var languagePicker: some View {
        if model.locales.isEmpty {
            LabeledContent {
                Text(TranscriptModel.name(of: model.locale))
            } label: {
                Text("Langue", bundle: .module)
            }
        } else {
            Picker(selection: Binding(get: { model.locale.identifier }, set: { model.locale = Locale(identifier: $0) })) {
                ForEach(model.locales, id: \.identifier) { locale in
                    Text(TranscriptModel.name(of: locale)).tag(locale.identifier)
                }
                // La langue choisie avant, si l'iPhone ne la propose plus : le choix reste lisible.
                if !model.locales.contains(where: { $0.identifier == model.locale.identifier }) {
                    Text(TranscriptModel.name(of: model.locale)).tag(model.locale.identifier)
                }
            } label: {
                Text("Langue", bundle: .module)
            }
            .disabled(isWorking)
            .accessibilityIdentifier("transcript.language")
        }
    }

    private var isWorking: Bool {
        switch model.phase {
        case .downloading, .transcribing: true
        default: false
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case .empty:
            startButton(title: Text("Transcrire", bundle: .module), id: "transcript.start")
        case .downloading(let fraction):
            VStack(alignment: .leading, spacing: 8) {
                Text("Téléchargement de la langue en cours.", bundle: .module)
                ProgressView(value: fraction)
                cancelButton
            }
            .accessibilityIdentifier("transcript.downloading")
        case .transcribing:
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Transcription en cours.", bundle: .module)
                }
                cancelButton
            }
            .accessibilityIdentifier("transcript.working")
        case .done(let text):
            doneContent(text)
        case .unavailable:
            message("Cette langue n'est pas prise en charge sur cet iPhone. Essaie-en une autre.", id: "transcript.unavailable")
        case .failed:
            message("La transcription n'a pas marché. Essaie encore.", id: "transcript.failed")
            startButton(title: Text("Réessayer", bundle: .module), id: "transcript.retry")
        case .missingFile:
            message("Ce son n'est pas sur cet iPhone.", id: "transcript.missing")
        }
    }

    @ViewBuilder
    private func doneContent(_ text: String) -> some View {
        if text.isEmpty {
            message("Je n'ai reconnu aucune parole dans ce son.", id: "transcript.nospeech")
        } else {
            Text(text)
                .textSelection(.enabled)
                .accessibilityIdentifier("transcript.text")
            if canInsert {
                Button {
                    onInsert(Self.lines(of: text))
                    dismiss()
                } label: {
                    Label {
                        Text("Insérer dans la note", bundle: .module)
                    } icon: {
                        Image(systemName: "text.insert")
                    }
                }
                .accessibilityIdentifier("transcript.insert")
            }
            Button {
                UIPasteboard.general.string = text
            } label: {
                Label {
                    Text("Copier", bundle: .module)
                } icon: {
                    Image(systemName: "doc.on.doc")
                }
            }
            .accessibilityIdentifier("transcript.copy")
        }
        startButton(title: Text("Transcrire de nouveau", bundle: .module), id: "transcript.again")
        Button(role: .destructive) {
            model.delete()
        } label: {
            Label {
                Text("Effacer la transcription", bundle: .module)
            } icon: {
                Image(systemName: "trash")
            }
        }
        .accessibilityIdentifier("transcript.delete")
    }

    /// Les lignes d'un texte transcrit : une par paragraphe de la note.
    static func lines(of text: String) -> [String] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private func startButton(title: Text, id: String) -> some View {
        Button {
            startTranscription()
        } label: {
            HStack {
                Label {
                    title
                } icon: {
                    Image(systemName: "waveform.badge.magnifyingglass")
                }
                if !plusGate.allows(.transcription) {
                    Spacer()
                    PlusBadge()
                }
            }
        }
        .accessibilityIdentifier(id)
    }

    /// Lance la transcription, ou montre l'écran d'abonnement sans Plus. Elle démarre si l'utilisateur s'abonne.
    private func startTranscription() {
        plusGate.perform(.transcription, entitlements: services.entitlements) { model.start() }
    }

    private var cancelButton: some View {
        Button(role: .cancel) {
            model.cancel()
        } label: {
            Text("Annuler", bundle: .module)
        }
        .accessibilityIdentifier("transcript.cancel")
    }

    private func message(_ key: LocalizedStringKey, id: String) -> some View {
        Text(key, bundle: .module)
            .foregroundStyle(.readableSecondary)
            .accessibilityIdentifier(id)
    }
}
