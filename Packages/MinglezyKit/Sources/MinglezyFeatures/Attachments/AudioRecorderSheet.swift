import AVFoundation
import MinglezyUI
import Observation
import SwiftUI
import UIKit

/// Enregistre un son avec le micro et le rend sous forme d'un fichier temporaire (décision D84). Le micro n'est demandé
/// qu'au premier enregistrement, jamais avant.
struct AudioRecorderSheet: View {
    /// Reçoit le fichier enregistré, le nom à lui donner, et si l'utilisateur veut aussi le transcrire (décision D119). Le fichier est
    /// temporaire : l'appelant le déplace.
    let onFinish: (URL, String, Bool) -> Void

    /// « Transcrire ensuite » : retenu d'un enregistrement à l'autre.
    @AppStorage("transcribeRecordings") private var transcribes = false

    @State private var recorder = VoiceRecorder()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()
                Text(Self.format(recorder.elapsed))
                    .font(.system(size: 56, weight: .light, design: .rounded).monospacedDigit())
                    .accessibilityIdentifier("recorder.time")

                ProgressView(value: Double(recorder.level))
                    .progressViewStyle(.linear)
                    .tint(.red)
                    .frame(maxWidth: 220)
                    .opacity(recorder.phase == .recording ? 1 : 0.25)
                    .accessibilityHidden(true)

                Text(message, bundle: .module)
                    .font(.callout)
                    .foregroundStyle(.readableSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)

                controls
                if recorder.phase != .denied {
                    Toggle(isOn: $transcribes) {
                        Text("Transcrire ensuite", bundle: .module)
                    }
                    .frame(maxWidth: 260)
                    .disabled(recorder.phase == .recording)
                    .accessibilityIdentifier("recorder.transcribe")
                }
                Spacer()
            }
            .frame(maxWidth: .infinity)
            .navigationTitle(Text("Enregistrer un son", bundle: .module))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        recorder.discard()
                        dismiss()
                    } label: {
                        Text("Annuler", bundle: .module)
                    }
                    .accessibilityIdentifier("recorder.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        guard let url = recorder.takeRecording() else { return }
                        onFinish(url, Self.name(), transcribes)
                        dismiss()
                    } label: {
                        Text("Ajouter", bundle: .module)
                    }
                    .disabled(recorder.phase != .recorded)
                    .accessibilityIdentifier("recorder.add")
                }
            }
        }
        .presentationDetents([.medium])
        .onChange(of: scenePhase) { _, phase in
            // En arrière-plan, l'enregistrement s'arrête : on garde ce qui a été enregistré.
            if phase != .active, recorder.phase == .recording { recorder.stop() }
            // iOS peut tuer l'app en arrière-plan : un enregistrement fini entre tout de suite dans la note, sinon il serait
            // perdu dans un fichier temporaire (D147).
            if phase == .background, let url = recorder.takeRecording() {
                onFinish(url, Self.name(), transcribes)
                dismiss()
            }
        }
        .onDisappear { recorder.discard() }
    }

    @ViewBuilder
    private var controls: some View {
        switch recorder.phase {
        case .denied:
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Text("Ouvrir les réglages", bundle: .module)
            }
            .buttonStyle(.borderedProminent)
        case .recording:
            Button {
                recorder.stop()
            } label: {
                recordShape(isRecording: true)
            }
            .accessibilityLabel(Text("Arrêter l'enregistrement", bundle: .module))
            .accessibilityIdentifier("recorder.stop")
        case .ready, .recorded:
            Button {
                Task { await recorder.start() }
            } label: {
                recordShape(isRecording: false)
            }
            .accessibilityLabel(
                recorder.phase == .recorded
                    ? Text("Recommencer l'enregistrement", bundle: .module) : Text("Lancer l'enregistrement", bundle: .module)
            )
            .accessibilityIdentifier("recorder.record")
        }
    }

    private func recordShape(isRecording: Bool) -> some View {
        ZStack {
            Circle().strokeBorder(.primary.opacity(0.25), lineWidth: 4).frame(width: 76, height: 76)
            RoundedRectangle(cornerRadius: isRecording ? 8 : 30)
                .fill(.red)
                .frame(width: isRecording ? 32 : 60, height: isRecording ? 32 : 60)
        }
        .animation(.snappy, value: isRecording)
    }

    private var message: LocalizedStringKey {
        switch recorder.phase {
        case .ready: "Appuie sur le bouton rouge pour commencer."
        case .recording: "Appuie pour arrêter quand tu as fini."
        case .recorded: "Ton enregistrement est prêt. Tu peux le refaire ou l'ajouter à ta note."
        case .denied: "Minglezy n'a pas le droit d'utiliser le micro. Tu peux l'autoriser dans les réglages."
        }
    }

    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// « Enregistrement du 6 nov. 2026 à 14:03 ».
    private static func name() -> String {
        String(
            format: String(localized: "Enregistrement du %@", bundle: .module),
            Date.now.formatted(date: .abbreviated, time: .shortened)
        )
    }
}

/// L'enregistreur : demande le micro, enregistre en AAC dans un fichier temporaire, mesure le niveau et le temps.
@MainActor
@Observable
final class VoiceRecorder: NSObject, AVAudioRecorderDelegate {
    enum Phase {
        case ready, recording, recorded, denied
    }

    private(set) var phase: Phase = .ready
    private(set) var elapsed: TimeInterval = 0
    /// Le niveau sonore de 0 à 1, pour la jauge.
    private(set) var level: Float = 0

    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var fileURL: URL?
    @ObservationIgnored private var interruption: (any NSObjectProtocol)?

    func start() async {
        guard await AVAudioApplication.requestRecordPermission() else {
            phase = .denied
            return
        }
        discardFile()
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
        ]
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let recorder = try AVAudioRecorder(url: url, settings: settings)
            recorder.isMeteringEnabled = true
            recorder.delegate = self
            guard recorder.record() else { return }
            self.recorder = recorder
            fileURL = url
            elapsed = 0
            phase = .recording
            // Un appel ou Siri met l'enregistreur en pause sans le terminer : on l'arrête en gardant ce qui a été pris (D147).
            interruption = NotificationCenter.default.addObserver(
                forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
            ) { [weak self] note in
                let began = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt)
                    .flatMap(AVAudioSession.InterruptionType.init(rawValue:)) == .began
                guard began else { return }
                MainActor.assumeIsolated { self?.stop() }
            }
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.tick() }
            }
        } catch {
            phase = .ready
        }
    }

    private func tick() {
        guard let recorder, recorder.isRecording else { return }
        recorder.updateMeters()
        elapsed = recorder.currentTime
        // De -50 dB (silence) à 0 dB (très fort) ramenés entre 0 et 1.
        level = max(0, min(1, (recorder.averagePower(forChannel: 0) + 50) / 50))
    }

    func stop() {
        // Selon la phase, pas selon `isRecording` : après une interruption, l'enregistreur est en pause et `isRecording` est faux.
        guard let recorder, phase == .recording else { return }
        elapsed = max(elapsed, recorder.currentTime)
        recorder.stop()
        finishSession()
        phase = .recorded
    }

    /// Rend le fichier et n'y touche plus : l'appelant en est maintenant propriétaire.
    func takeRecording() -> URL? {
        guard phase == .recorded, let url = fileURL else { return nil }
        fileURL = nil
        return url
    }

    /// Arrête tout et supprime ce qui a été enregistré, sauf si l'appelant l'a déjà repris.
    func discard() {
        if recorder?.isRecording == true { recorder?.stop() }
        finishSession()
        discardFile()
        if phase != .denied { phase = .ready }
    }

    private func discardFile() {
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
        fileURL = nil
    }

    private func finishSession() {
        timer?.invalidate()
        timer = nil
        if let interruption { NotificationCenter.default.removeObserver(interruption) }
        interruption = nil
        level = 0
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            // Une interruption (appel, autre app) arrête l'enregistrement : ce qui a été pris est gardé.
            guard let self, self.phase == .recording else { return }
            self.finishSession()
            self.phase = flag ? .recorded : .ready
        }
    }
}
