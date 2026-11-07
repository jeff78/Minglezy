import AVFoundation
import Foundation
import Speech

/// Ce qu'il faut pour transcrire dans une langue (décision D119).
public enum TranscriptionAvailability: Sendable, Equatable {
    /// Le modèle de la langue est sur l'iPhone : on peut transcrire tout de suite.
    case ready
    /// La langue est prise en charge, mais iOS doit d'abord télécharger son modèle.
    case needsDownload
    /// Cet iPhone ou cette langue n'est pas pris en charge.
    case unsupported
}

public enum TranscriptionError: Error, Equatable {
    case unsupportedLanguage
    case unreadableFile
}

/// Transcrit un son en texte, sur l'appareil. Un protocole pour que les tests n'aient pas besoin du moteur de parole d'iOS.
public protocol AudioTranscribing: Sendable {
    /// Les langues prises en charge, pour les proposer à l'utilisateur.
    func supportedLocales() async -> [Locale]
    func availability(for locale: Locale) async -> TranscriptionAvailability
    /// Télécharge le modèle de la langue s'il manque. `progress` va de 0 à 1.
    func prepare(locale: Locale, progress: @escaping @Sendable (Double) -> Void) async throws
    /// Le texte du fichier son. Rien ne quitte l'iPhone.
    func transcribe(fileAt url: URL, locale: Locale) async throws -> String
}

/// Le moteur de parole du système (`SpeechAnalyzer`, iOS 26). Tout se passe sur l'appareil, sans serveur.
public struct SystemAudioTranscriber: AudioTranscribing {
    public init() {}

    public func supportedLocales() async -> [Locale] {
        guard SpeechTranscriber.isAvailable else { return [] }
        return await SpeechTranscriber.supportedLocales
    }

    private func module(for locale: Locale) async throws -> SpeechTranscriber {
        guard SpeechTranscriber.isAvailable, let supported = await SpeechTranscriber.supportedLocale(equivalentTo: locale) else {
            throw TranscriptionError.unsupportedLanguage
        }
        return SpeechTranscriber(locale: supported, preset: .transcription)
    }

    public func availability(for locale: Locale) async -> TranscriptionAvailability {
        guard let module = try? await module(for: locale) else { return .unsupported }
        switch await AssetInventory.status(forModules: [module]) {
        case .installed: return .ready
        case .supported, .downloading: return .needsDownload
        case .unsupported: return .unsupported
        @unknown default: return .unsupported
        }
    }

    public func prepare(locale: Locale, progress: @escaping @Sendable (Double) -> Void) async throws {
        let module = try await module(for: locale)
        guard let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) else { return }
        let observation = request.progress.observe(\.fractionCompleted, options: [.new]) { value, _ in
            progress(value.fractionCompleted)
        }
        defer { observation.invalidate() }
        try await request.downloadAndInstall()
        progress(1)
    }

    public func transcribe(fileAt url: URL, locale: Locale) async throws -> String {
        let module = try await module(for: locale)
        guard let file = try? AVAudioFile(forReading: url) else { throw TranscriptionError.unreadableFile }
        let analyzer = SpeechAnalyzer(modules: [module])
        // Les résultats arrivent pendant l'analyse : on les rassemble en parallèle.
        let collecting = Task { () -> [String] in
            var pieces: [String] = []
            for try await result in module.results {
                pieces.append(String(result.text.characters))
            }
            return pieces
        }
        do {
            try await withTaskCancellationHandler {
                if let last = try await analyzer.analyzeSequence(from: file) {
                    try await analyzer.finalizeAndFinish(through: last)
                } else {
                    await analyzer.cancelAndFinishNow()
                }
            } onCancel: {
                collecting.cancel()
                Task { await analyzer.cancelAndFinishNow() }
            }
        } catch {
            collecting.cancel()
            throw error
        }
        return Self.joined(try await collecting.value)
    }

    /// Les morceaux de texte rendus par le moteur, mis bout à bout avec une espace, sans espaces en trop.
    static func joined(_ pieces: [String]) -> String {
        pieces
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }
}

/// Un faux moteur pour les tests et les démonstrations : il rend un texte fixé, sans toucher au moteur de parole.
public struct FakeAudioTranscriber: AudioTranscribing {
    public var locales: [Locale]
    public var status: TranscriptionAvailability
    public var result: Result<String, TranscriptionError>
    /// Un délai pour pouvoir annuler ou voir l'attente à l'écran.
    public var delay: Duration

    public init(
        locales: [Locale] = [Locale(identifier: "fr-FR"), Locale(identifier: "en-US")],
        status: TranscriptionAvailability = .ready,
        result: Result<String, TranscriptionError> = .success("Bonjour, ceci est une transcription."),
        delay: Duration = .zero
    ) {
        self.locales = locales
        self.status = status
        self.result = result
        self.delay = delay
    }

    public func supportedLocales() async -> [Locale] { locales }
    public func availability(for locale: Locale) async -> TranscriptionAvailability { status }

    public func prepare(locale: Locale, progress: @escaping @Sendable (Double) -> Void) async throws {
        progress(0.5)
        try await Task.sleep(for: delay)
        progress(1)
    }

    public func transcribe(fileAt url: URL, locale: Locale) async throws -> String {
        try await Task.sleep(for: delay)
        return try result.get()
    }
}
