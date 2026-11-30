import SwiftUI

@main
struct LumivibeApp: App {
    @StateObject private var auth: SpotifyAuth
    @StateObject private var poller: NowPlayingPoller

    init() {
        let auth = SpotifyAuth(clientID: AppConfig.spotifyClientID)
        _auth = StateObject(wrappedValue: auth)
        _poller = StateObject(wrappedValue: NowPlayingPoller(auth: auth))
    }

    var body: some Scene {
        WindowGroup {
            NowPlayingView()
                .environmentObject(auth)
                .environmentObject(poller)
        }
    }
}
