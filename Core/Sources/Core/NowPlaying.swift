import Foundation

/// What is currently playing, reduced to what Lumivibe needs.
public struct NowPlaying: Equatable, Sendable {
    public var trackID: String?
    public var title: String
    public var artists: [String]
    public var album: String
    public var artURL: URL?
    public var isPlaying: Bool
    public var progressMs: Int?
    public var durationMs: Int?

    public init(trackID: String?, title: String, artists: [String], album: String,
                artURL: URL?, isPlaying: Bool, progressMs: Int?, durationMs: Int?) {
        self.trackID = trackID
        self.title = title
        self.artists = artists
        self.album = album
        self.artURL = artURL
        self.isPlaying = isPlaying
        self.progressMs = progressMs
        self.durationMs = durationMs
    }
}

/// Parses the body of `GET /v1/me/player/currently-playing`.
///
/// HTTP 204 (nothing playing) has an empty body: callers should treat it as `nil`
/// without calling the parser. Ads/unknown items come back with `item == null`;
/// those also yield `nil` art but keep `isPlaying`.
public enum NowPlayingParser {
    public static func parse(_ data: Data, preferredMinArtWidth: Int = 64) throws -> NowPlaying? {
        if data.isEmpty { return nil }
        let dto = try JSONDecoder().decode(CurrentlyPlayingDTO.self, from: data)
        guard let item = dto.item else {
            return NowPlaying(trackID: nil, title: "", artists: [], album: "", artURL: nil,
                              isPlaying: dto.is_playing ?? false, progressMs: dto.progress_ms,
                              durationMs: nil)
        }
        let images = item.album?.images ?? []
        return NowPlaying(
            trackID: item.id,
            title: item.name ?? "",
            artists: (item.artists ?? []).compactMap(\.name),
            album: item.album?.name ?? "",
            artURL: pickImage(images, minWidth: preferredMinArtWidth).flatMap { URL(string: $0.url) },
            isPlaying: dto.is_playing ?? false,
            progressMs: dto.progress_ms,
            durationMs: item.duration_ms)
    }

    /// Smallest image at least `minWidth` wide; otherwise the largest available.
    static func pickImage(_ images: [ImageDTO], minWidth: Int) -> ImageDTO? {
        let sized = images.filter { ($0.width ?? 0) >= minWidth }
        if let best = sized.min(by: { ($0.width ?? 0) < ($1.width ?? 0) }) { return best }
        return images.max(by: { ($0.width ?? 0) < ($1.width ?? 0) }) ?? images.first
    }

    struct CurrentlyPlayingDTO: Decodable {
        let is_playing: Bool?
        let progress_ms: Int?
        let item: ItemDTO?
    }
    struct ItemDTO: Decodable {
        let id: String?
        let name: String?
        let duration_ms: Int?
        let artists: [ArtistDTO]?
        let album: AlbumDTO?
    }
    struct ArtistDTO: Decodable { let name: String? }
    struct AlbumDTO: Decodable {
        let name: String?
        let images: [ImageDTO]?
    }
    struct ImageDTO: Decodable {
        let url: String
        let width: Int?
        let height: Int?
    }
}

/// How long to wait before the next poll.
public struct PollingPolicy: Sendable {
    public var playing: TimeInterval
    public var paused: TimeInterval
    public var idle: TimeInterval

    public init(playing: TimeInterval = 2.5, paused: TimeInterval = 10, idle: TimeInterval = 15) {
        self.playing = playing
        self.paused = paused
        self.idle = idle
    }

    /// `retryAfter` (from a 429 response) always wins if it is longer.
    public func nextDelay(for state: NowPlaying?, retryAfter: TimeInterval? = nil) -> TimeInterval {
        let base: TimeInterval
        switch state {
        case nil: base = idle
        case let s? where s.isPlaying: base = playing
        default: base = paused
        }
        if let retryAfter, retryAfter > base { return retryAfter }
        return base
    }
}
