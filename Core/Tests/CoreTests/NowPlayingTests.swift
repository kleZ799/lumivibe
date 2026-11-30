import XCTest
@testable import Core

final class NowPlayingTests: XCTestCase {
    let sample = """
    {
      "is_playing": true,
      "progress_ms": 42000,
      "currently_playing_type": "track",
      "item": {
        "id": "abc123",
        "name": "Song",
        "duration_ms": 200000,
        "artists": [{"name": "A"}, {"name": "B"}],
        "album": {
          "name": "Album",
          "images": [
            {"url": "https://i.scdn.co/image/640", "width": 640, "height": 640},
            {"url": "https://i.scdn.co/image/300", "width": 300, "height": 300},
            {"url": "https://i.scdn.co/image/64",  "width": 64,  "height": 64}
          ]
        }
      }
    }
    """.data(using: .utf8)!

    func testParsesTrack() throws {
        let np = try XCTUnwrap(NowPlayingParser.parse(sample))
        XCTAssertEqual(np.trackID, "abc123")
        XCTAssertEqual(np.title, "Song")
        XCTAssertEqual(np.artists, ["A", "B"])
        XCTAssertEqual(np.album, "Album")
        XCTAssertTrue(np.isPlaying)
        XCTAssertEqual(np.artURL?.absoluteString, "https://i.scdn.co/image/64")
    }

    func testPrefersLargerArtWhenAsked() throws {
        let np = try XCTUnwrap(NowPlayingParser.parse(sample, preferredMinArtWidth: 100))
        XCTAssertEqual(np.artURL?.absoluteString, "https://i.scdn.co/image/300")
    }

    func testEmptyBodyIsNothingPlaying() throws {
        XCTAssertNil(try NowPlayingParser.parse(Data()))
    }

    func testNullItem() throws {
        let data = #"{"is_playing": true, "item": null, "currently_playing_type": "ad"}"#.data(using: .utf8)!
        let np = try XCTUnwrap(NowPlayingParser.parse(data))
        XCTAssertNil(np.artURL)
        XCTAssertTrue(np.isPlaying)
    }

    func testPollingPolicy() {
        let p = PollingPolicy()
        let playing = NowPlaying(trackID: "x", title: "", artists: [], album: "", artURL: nil,
                                 isPlaying: true, progressMs: nil, durationMs: nil)
        var paused = playing
        paused.isPlaying = false
        XCTAssertEqual(p.nextDelay(for: playing), 2.5)
        XCTAssertEqual(p.nextDelay(for: paused), 10)
        XCTAssertEqual(p.nextDelay(for: nil), 15)
        XCTAssertEqual(p.nextDelay(for: playing, retryAfter: 30), 30)
        XCTAssertEqual(p.nextDelay(for: playing, retryAfter: 1), 2.5)
    }
}
