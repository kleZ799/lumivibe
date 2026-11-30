import Foundation
import AVFoundation

/// Keeps Lumivibe running with the screen locked by playing silence.
///
/// - Category `.playback` + `.mixWithOthers`: never pauses Spotify and never
///   becomes the "Now Playing" app, so CarPlay keeps showing Spotify.
/// - Only started in Sync mode; stopped on Handoff.
/// - Restarts itself after interruptions (phone calls, Siri).
@MainActor
final class KeepAlive: ObservableObject {
    @Published private(set) var isActive = false
    @Published private(set) var lastError: String?

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var configured = false
    private var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification,
                                            object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            MainActor.assumeIsolated {
                if raw == AVAudioSession.InterruptionType.ended.rawValue, self?.isActive == true {
                    self?.restart()
                }
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification,
                                            object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.configured = false
                if self?.isActive == true { self?.restart() }
            }
        })
    }

    func start() {
        isActive = true
        restart()
    }

    func stop() {
        isActive = false
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false)
    }

    private func restart() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            if !configured { configure() }
            if !engine.isRunning { try engine.start() }
            if !player.isPlaying { player.play() }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func configure() {
        let format = engine.mainMixerNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0,
              let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(format.sampleRate)) else { return }
        silence.frameLength = silence.frameCapacity
        if let channels = silence.floatChannelData {
            for ch in 0..<Int(format.channelCount) {
                channels[ch].update(repeating: 0, count: Int(silence.frameLength))
            }
        }
        if player.engine == nil { engine.attach(player) }
        engine.connect(player, to: engine.mainMixerNode, format: format)
        player.scheduleBuffer(silence, at: nil, options: .loops)
        configured = true
    }
}
