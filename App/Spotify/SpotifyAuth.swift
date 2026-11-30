import Foundation
import AuthenticationServices
import Core

enum SpotifyAuthError: LocalizedError {
    case notConfigured
    case notSignedIn
    case tokenRequestFailed(Int, String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "Spotify Client ID is not set in the app yet."
        case .notSignedIn: return "Not signed in to Spotify."
        case .tokenRequestFailed(let code, let body): return "Spotify login failed (HTTP \(code)): \(body)"
        }
    }
}

/// Spotify login with Authorization Code + PKCE. Tokens live in the Keychain.
@MainActor
final class SpotifyAuth: ObservableObject {
    @Published private(set) var isSignedIn = false
    @Published var lastError: String?

    let config: SpotifyAuthConfig
    private var tokens: SpotifyTokens?
    private var refreshTask: Task<SpotifyTokens, Error>?
    private static let keychainAccount = "tokens"

    /// `authenticate(url, callbackScheme)` shows the Spotify login page and
    /// returns the callback URL. Supplied by the view (WebAuthenticationSession).
    typealias Authenticate = (URL, String) async throws -> URL

    init(clientID: String) {
        config = SpotifyAuthConfig(clientID: clientID)
        if let data = KeychainStore.load(account: Self.keychainAccount),
           let saved = try? JSONDecoder().decode(SpotifyTokens.self, from: data) {
            tokens = saved
            isSignedIn = true
        }
    }

    var isConfigured: Bool { !config.clientID.trimmingCharacters(in: .whitespaces).isEmpty }

    func signIn(using authenticate: Authenticate) async {
        lastError = nil
        guard isConfigured else { lastError = SpotifyAuthError.notConfigured.localizedDescription; return }
        let verifier = PKCE.makeVerifier()
        let state = PKCE.makeVerifier(byteCount: 16)
        let url = SpotifyAuthRequests.authorizeURL(config: config,
                                                   codeChallenge: PKCE.challenge(for: verifier),
                                                   state: state)
        do {
            let callback = try await authenticate(url, config.callbackScheme)
            let code = try SpotifyCallback.code(from: callback, expectedState: state)
            let body = SpotifyAuthRequests.codeExchangeBody(code: code, verifier: verifier, config: config)
            store(try await postToken(body: body, previousRefreshToken: nil))
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // User closed the login sheet — not an error.
        } catch SpotifyCallbackError.denied(let reason) {
            lastError = "Spotify login was declined (\(reason))."
        } catch {
            lastError = error.localizedDescription
        }
    }

    func signOut() {
        refreshTask?.cancel()
        refreshTask = nil
        tokens = nil
        KeychainStore.delete(account: Self.keychainAccount)
        isSignedIn = false
    }

    /// A non-expired access token, refreshing if needed.
    func validAccessToken() async throws -> String {
        guard let tokens else { throw SpotifyAuthError.notSignedIn }
        if !tokens.isExpired(now: Date()) { return tokens.accessToken }
        return try await refresh()
    }

    /// Forces a refresh (also used after an HTTP 401). Concurrent callers share one request.
    func refresh() async throws -> String {
        if let refreshTask { return try await refreshTask.value.accessToken }
        guard let refreshToken = tokens?.refreshToken else { signOut(); throw SpotifyAuthError.notSignedIn }
        let body = SpotifyAuthRequests.refreshBody(refreshToken: refreshToken, config: config)
        let task = Task { try await self.postToken(body: body, previousRefreshToken: refreshToken) }
        refreshTask = task
        defer { refreshTask = nil }
        do {
            let new = try await task.value
            store(new)
            return new.accessToken
        } catch SpotifyAuthError.tokenRequestFailed(let code, let body) where code == 400 || code == 401 {
            // Refresh token revoked or invalid — user must log in again.
            signOut()
            lastError = "Spotify session expired, please log in again."
            throw SpotifyAuthError.tokenRequestFailed(code, body)
        }
    }

    private func store(_ new: SpotifyTokens) {
        tokens = new
        if let data = try? JSONEncoder().encode(new) {
            try? KeychainStore.save(data, account: Self.keychainAccount)
        }
        isSignedIn = true
    }

    private func postToken(body: Data, previousRefreshToken: String?) async throws -> SpotifyTokens {
        var request = URLRequest(url: SpotifyAuthConfig.tokenEndpoint)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw SpotifyAuthError.tokenRequestFailed(status, String(decoding: data.prefix(300), as: UTF8.self))
        }
        return try SpotifyTokens.parse(data, now: Date(), previousRefreshToken: previousRefreshToken)
    }
}
