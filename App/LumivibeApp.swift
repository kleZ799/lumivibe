import SwiftUI

@main
struct LumivibeApp: App {
    @StateObject private var auth: SpotifyAuth
    @StateObject private var poller: NowPlayingPoller
    @StateObject private var mock: MockController
    @StateObject private var pipeline: LightPipeline
    @StateObject private var explorer = BLEExplorer()
    @StateObject private var cardi = CardiBLEController()

    init() {
        let auth = SpotifyAuth(clientID: AppConfig.spotifyClientID)
        let poller = NowPlayingPoller(auth: auth)
        let mock = MockController()
        _auth = StateObject(wrappedValue: auth)
        _poller = StateObject(wrappedValue: poller)
        _mock = StateObject(wrappedValue: mock)
        _pipeline = StateObject(wrappedValue: LightPipeline(controller: mock, poller: poller))
    }

    var body: some Scene {
        WindowGroup {
            TabView {
                NowPlayingView()
                    .tabItem { Label("Now Playing", systemImage: "music.note") }
                LightsView()
                    .tabItem { Label("Lights", systemImage: "lightbulb") }
                BLEExplorerView()
                    .tabItem { Label("Bluetooth", systemImage: "antenna.radiowaves.left.and.right") }
            }
            .environmentObject(auth)
            .environmentObject(poller)
            .environmentObject(mock)
            .environmentObject(pipeline)
            .environmentObject(explorer)
            .environmentObject(cardi)
        }
    }
}
