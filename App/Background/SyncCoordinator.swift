import Foundation
import Combine

/// Owns the two modes:
///
/// - **Sync**: car lights follow the music, also with the phone locked.
///   Silent audio keep-alive on, Spotify polled in the background, Bluetooth
///   auto-reconnects, mode is remembered so it resumes if iOS relaunches us.
/// - **Handoff**: everything off. Pipeline stopped, keep-alive stopped,
///   auto-reconnect off, scanning stopped, controller fully disconnected —
///   Cardi Magic can connect. Spotify is polled only while the app is open.
@MainActor
final class SyncCoordinator: ObservableObject {
    enum Mode: String {
        case sync
        case handoff
    }

    @Published private(set) var mode: Mode

    private let auth: SpotifyAuth
    private let poller: NowPlayingPoller
    private let pipeline: LightPipeline
    private let cardi: CardiBLEController
    private let keepAlive: KeepAlive
    private var isForeground = true
    private var cancellables: Set<AnyCancellable> = []
    private static let modeKey = "sync.mode"

    init(auth: SpotifyAuth, poller: NowPlayingPoller, pipeline: LightPipeline,
         cardi: CardiBLEController, keepAlive: KeepAlive) {
        self.auth = auth
        self.poller = poller
        self.pipeline = pipeline
        self.cardi = cardi
        self.keepAlive = keepAlive
        mode = Mode(rawValue: UserDefaults.standard.string(forKey: Self.modeKey) ?? "") ?? .handoff

        auth.$isSignedIn
            .dropFirst()
            .sink { [weak self] _ in self?.updatePolling() }
            .store(in: &cancellables)

        if mode == .sync {
            // App was (re)launched while in Sync — possibly by iOS in the background.
            enterSync()
        } else {
            cardi.autoReconnect = false
        }
        updatePolling()
    }

    func startSync() {
        mode = .sync
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
        enterSync()
        updatePolling()
    }

    /// One tap: fully release the controller for Cardi Magic.
    func handoff() {
        mode = .handoff
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey)
        pipeline.stop()
        cardi.autoReconnect = false   // first, so nothing reconnects
        cardi.stopScan()
        cardi.disconnect()
        keepAlive.stop()
        updatePolling()
    }

    func scenePhaseChanged(isActive: Bool) {
        isForeground = isActive
        updatePolling()
    }

    private func enterSync() {
        pipeline.use(cardi)
        cardi.autoReconnect = true
        cardi.connectSaved()
        keepAlive.start()
        pipeline.start()
    }

    private func updatePolling() {
        if auth.isSignedIn && (isForeground || mode == .sync) {
            poller.start()
        } else {
            poller.stop()
        }
    }
}
