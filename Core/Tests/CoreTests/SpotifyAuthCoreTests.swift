import XCTest
@testable import Core

final class SpotifyAuthCoreTests: XCTestCase {
    let config = SpotifyAuthConfig(clientID: "abc")

    func testChallengeMatchesIndependentSHA256() {
        // Expected value computed independently with Python:
        // base64url(sha256(verifier)) without padding.
        XCTAssertEqual(PKCE.challenge(for: "dBjftJeZ4CVP-mJ92K73hHkbz3JdBvlZgPrz71Cu7MCw"),
                       "8F50d1l4mJ9wEja1hZGmM8kG1Pgf54ygWGNSRDb4KWg")
    }

    func testVerifierShapeAndRandomness() {
        let v = PKCE.makeVerifier()
        XCTAssertTrue((43...128).contains(v.count))
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        XCTAssertTrue(v.unicodeScalars.allSatisfy { allowed.contains($0) })
        XCTAssertNotEqual(v, PKCE.makeVerifier())
    }

    func testAuthorizeURL() throws {
        let url = SpotifyAuthRequests.authorizeURL(config: config, codeChallenge: "ch", state: "st")
        let items = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        func v(_ n: String) -> String? { items.first { $0.name == n }?.value }
        XCTAssertEqual(url.host, "accounts.spotify.com")
        XCTAssertEqual(v("client_id"), "abc")
        XCTAssertEqual(v("response_type"), "code")
        XCTAssertEqual(v("redirect_uri"), "lumivibe://callback")
        XCTAssertEqual(v("code_challenge_method"), "S256")
        XCTAssertEqual(v("code_challenge"), "ch")
        XCTAssertEqual(v("state"), "st")
        XCTAssertEqual(v("scope"), "user-read-currently-playing user-read-playback-state")
        XCTAssertEqual(config.callbackScheme, "lumivibe")
    }

    func testCodeExchangeBodyIsEncodedAndHasNoSecret() {
        let body = String(decoding: SpotifyAuthRequests.codeExchangeBody(code: "c d", verifier: "v", config: config), as: UTF8.self)
        XCTAssertTrue(body.contains("grant_type=authorization_code"))
        XCTAssertTrue(body.contains("code=c%20d"))
        XCTAssertTrue(body.contains("redirect_uri=lumivibe%3A%2F%2Fcallback"))
        XCTAssertTrue(body.contains("code_verifier=v"))
        XCTAssertFalse(body.contains("client_secret"))
    }

    func testRefreshBody() {
        let body = String(decoding: SpotifyAuthRequests.refreshBody(refreshToken: "r", config: config), as: UTF8.self)
        XCTAssertEqual(body, "grant_type=refresh_token&refresh_token=r&client_id=abc")
    }

    func testCallbackParsing() throws {
        XCTAssertEqual(try SpotifyCallback.code(from: URL(string: "lumivibe://callback?code=XYZ&state=s1")!, expectedState: "s1"), "XYZ")
        XCTAssertThrowsError(try SpotifyCallback.code(from: URL(string: "lumivibe://callback?code=XYZ&state=bad")!, expectedState: "s1")) {
            XCTAssertEqual($0 as? SpotifyCallbackError, .stateMismatch)
        }
        XCTAssertThrowsError(try SpotifyCallback.code(from: URL(string: "lumivibe://callback?error=access_denied&state=s1")!, expectedState: "s1")) {
            XCTAssertEqual($0 as? SpotifyCallbackError, .denied("access_denied"))
        }
        XCTAssertThrowsError(try SpotifyCallback.code(from: URL(string: "lumivibe://callback?state=s1")!, expectedState: "s1")) {
            XCTAssertEqual($0 as? SpotifyCallbackError, .missingCode)
        }
    }

    func testTokenParsingAndExpiry() throws {
        let now = Date(timeIntervalSince1970: 1000)
        let json = #"{"access_token":"A","token_type":"Bearer","expires_in":3600,"refresh_token":"R","scope":"x"}"#
        let t = try SpotifyTokens.parse(Data(json.utf8), now: now)
        XCTAssertEqual(t.accessToken, "A")
        XCTAssertEqual(t.refreshToken, "R")
        XCTAssertEqual(t.expiresAt, now.addingTimeInterval(3600))
        XCTAssertFalse(t.isExpired(now: now))
        XCTAssertTrue(t.isExpired(now: now.addingTimeInterval(3550)))
    }

    func testRefreshKeepsOldRefreshToken() throws {
        let json = #"{"access_token":"A2","expires_in":3600}"#
        let t = try SpotifyTokens.parse(Data(json.utf8), now: Date(), previousRefreshToken: "OLD")
        XCTAssertEqual(t.refreshToken, "OLD")
    }
}
