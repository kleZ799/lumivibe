import Foundation
import UIKit
import Core

/// Polls Spotify's currently-playing endpoint.
/// ~2.5 s while playing, slower when paused/idle, honours Retry-After on 429,
/// and downloads album art only when the image URL changes.
/// Phase 2: runs only while the app is in the foreground.
@MainActor
final class NowPlayingPoller: ObservableObject {
    @Published private(set) var nowPlaying: NowPlaying?
    @Published private(set) var artwork: UIImage?
    /// Light colour picked from the current artwork (phase 3).
    @Published private(set) var extraction: ColorExtraction?
    @Published private(set) var status = "Not started"
    @Published private(set) var lastUpdate: Date?

    private let auth: SpotifyAuth
    private let policy = PollingPolicy()
    private var loopTask: Task<Void, Never>?
    private var artURL: URL?

    private static let endpoint = URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!

    init(auth: SpotifyAuth) {
        self.auth = auth
    }

    var isRunning: Bool { loopTask != nil }

    func start() {
        guard loopTask == nil else { return }
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let delay = await self.pollOnce()
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
    }

    func stop() {
        loopTask?.cancel()
        loopTask = nil
        status = "Paused"
    }

    /// One request; returns how long to wait before the next one.
    func pollOnce() async -> TimeInterval {
        guard auth.isSignedIn else {
            status = "Not signed in"
            return policy.idle
        }
        do {
            var token = try await auth.validAccessToken()
            var (data, http) = try await fetch(token: token)
            if http.statusCode == 401 {
                token = try await auth.refresh()
                (data, http) = try await fetch(token: token)
            }
            switch http.statusCode {
            case 200:
                apply(try NowPlayingParser.parse(data))
            case 204:
                apply(nil)
            case 429:
                let retryAfter = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 30
                status = "Rate limited by Spotify, waiting \(Int(retryAfter)) s"
                return policy.nextDelay(for: nowPlaying, retryAfter: retryAfter)
            case 403:
                status = "Spotify refused (403). Check Premium and that your account is under User Management."
                return policy.idle
            default:
                status = "Spotify error HTTP \(http.statusCode)"
                return policy.paused
            }
            return policy.nextDelay(for: nowPlaying)
        } catch is CancellationError {
            return policy.idle
        } catch {
            if (error as? URLError)?.code == .cancelled { return policy.idle }
            status = "Error: \(error.localizedDescription)"
            return policy.paused
        }
    }

    private func fetch(token: String) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: Self.endpoint)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }

    private func apply(_ np: NowPlaying?) {
        nowPlaying = np
        lastUpdate = Date()
        switch np {
        case nil: status = "Nothing playing"
        case let np? where np.isPlaying: status = "Playing"
        default: status = "Paused in Spotify"
        }
        let newURL = np?.artURL
        guard newURL != artURL else { return }   // same art → no re-download
        artURL = newURL
        guard let newURL else {
            artwork = nil
            extraction = nil
            return
        }
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: newURL),
                  let image = UIImage(data: data) else { return }
            let extractor = ColorExtractor()
            let result: ColorExtraction? = await Task.detached(priority: .userInitiated) {
                ArtworkSampler.pixels(fromImageData: data).map { extractor.extract(from: $0) }
            }.value
            await MainActor.run {
                guard let self, self.artURL == newURL else { return } // track changed meanwhile
                self.artwork = image
                self.extraction = result
            }
        }
    }
}
