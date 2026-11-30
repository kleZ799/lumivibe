import Foundation
import CryptoKit

/// PKCE helpers (RFC 7636). No client secret is ever used.
public enum PKCE {
    /// Random URL-safe string. 64 bytes → 86 chars (spec allows 43...128).
    public static func makeVerifier(byteCount: Int = 64) -> String {
        var rng = SystemRandomNumberGenerator()
        let bytes = (0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &rng) }
        return base64URL(Data(bytes))
    }

    /// S256 challenge for a verifier.
    public static func challenge(for verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    public static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

public struct SpotifyAuthConfig: Sendable, Equatable {
    public var clientID: String
    public var redirectURI: String
    public var scopes: [String]

    public init(clientID: String,
                redirectURI: String = "lumivibe://callback",
                scopes: [String] = ["user-read-currently-playing", "user-read-playback-state"]) {
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.scopes = scopes
    }

    /// The custom URL scheme part of `redirectURI` (e.g. "lumivibe").
    public var callbackScheme: String {
        URL(string: redirectURI)?.scheme ?? "lumivibe"
    }

    public static let authorizeEndpoint = URL(string: "https://accounts.spotify.com/authorize")!
    public static let tokenEndpoint = URL(string: "https://accounts.spotify.com/api/token")!
}

public enum SpotifyAuthRequests {
    public static func authorizeURL(config: SpotifyAuthConfig, codeChallenge: String, state: String) -> URL {
        var c = URLComponents(url: SpotifyAuthConfig.authorizeEndpoint, resolvingAgainstBaseURL: false)!
        c.queryItems = [
            URLQueryItem(name: "client_id", value: config.clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: config.redirectURI),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "scope", value: config.scopes.joined(separator: " ")),
        ]
        return c.url!
    }

    public static func codeExchangeBody(code: String, verifier: String, config: SpotifyAuthConfig) -> Data {
        formBody([
            ("grant_type", "authorization_code"),
            ("code", code),
            ("redirect_uri", config.redirectURI),
            ("client_id", config.clientID),
            ("code_verifier", verifier),
        ])
    }

    public static func refreshBody(refreshToken: String, config: SpotifyAuthConfig) -> Data {
        formBody([
            ("grant_type", "refresh_token"),
            ("refresh_token", refreshToken),
            ("client_id", config.clientID),
        ])
    }

    static func formBody(_ pairs: [(String, String)]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let s = pairs.map { k, v in
            "\(k.addingPercentEncoding(withAllowedCharacters: allowed)!)=\(v.addingPercentEncoding(withAllowedCharacters: allowed)!)"
        }.joined(separator: "&")
        return Data(s.utf8)
    }
}

public enum SpotifyCallbackError: Error, Equatable {
    case stateMismatch
    case denied(String)
    case missingCode
}

public enum SpotifyCallback {
    /// Extracts the authorization code from `lumivibe://callback?code=...&state=...`.
    public static func code(from url: URL, expectedState: String) throws -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        if let error = value("error") { throw SpotifyCallbackError.denied(error) }
        guard value("state") == expectedState else { throw SpotifyCallbackError.stateMismatch }
        guard let code = value("code"), !code.isEmpty else { throw SpotifyCallbackError.missingCode }
        return code
    }
}

public struct SpotifyTokens: Codable, Equatable, Sendable {
    public var accessToken: String
    public var refreshToken: String?
    public var expiresAt: Date

    public init(accessToken: String, refreshToken: String?, expiresAt: Date) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresAt = expiresAt
    }

    /// True if the token expires within `leeway` seconds.
    public func isExpired(now: Date, leeway: TimeInterval = 60) -> Bool {
        now.addingTimeInterval(leeway) >= expiresAt
    }

    /// Parses Spotify's token response. Spotify may omit `refresh_token` on
    /// refresh; then the previous one is kept.
    public static func parse(_ data: Data, now: Date, previousRefreshToken: String? = nil) throws -> SpotifyTokens {
        struct DTO: Decodable {
            let access_token: String
            let expires_in: Double
            let refresh_token: String?
        }
        let dto = try JSONDecoder().decode(DTO.self, from: data)
        return SpotifyTokens(accessToken: dto.access_token,
                             refreshToken: dto.refresh_token ?? previousRefreshToken,
                             expiresAt: now.addingTimeInterval(dto.expires_in))
    }
}
