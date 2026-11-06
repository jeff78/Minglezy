import AVFoundation
import Foundation

/// La lecture d'un son. Un seul son joue à la fois : en lancer un arrête le précédent.
@MainActor
final class AudioClip: NSObject, AVAudioPlayerDelegate {
    private static weak var playing: AudioClip?

    private let player: AVAudioPlayer?
    private var timer: Timer?
    var onUpdate: (() -> Void)?

    init(url: URL) {
        player = try? AVAudioPlayer(contentsOf: url)
        super.init()
        player?.delegate = self
        player?.prepareToPlay()
    }

    var duration: TimeInterval { player?.duration ?? 0 }
    var currentTime: TimeInterval { player?.currentTime ?? 0 }
    var isPlaying: Bool { player?.isPlaying ?? false }

    func toggle() {
        guard let player else { return }
        if player.isPlaying {
            player.pause()
            stopTimer()
        } else {
            if Self.playing !== self { Self.playing?.pause() }
            // Le son se lit même quand l'interrupteur de sonnerie est coupé, comme dans Notes.
            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try? AVAudioSession.sharedInstance().setActive(true)
            player.play()
            Self.playing = self
            startTimer()
        }
        onUpdate?()
    }

    func pause() {
        player?.pause()
        stopTimer()
        onUpdate?()
    }

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.onUpdate?() }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.player?.currentTime = 0
            self?.stopTimer()
            self?.onUpdate?()
        }
    }

    deinit {
        MainActor.assumeIsolated {
            timer?.invalidate()
            player?.stop()
        }
    }
}
