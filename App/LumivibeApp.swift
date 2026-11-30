import SwiftUI

@main
struct LumivibeApp: App {
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var auth: SpotifyAuth
    @StateObject private var poller: NowPlayingPoller
    @StateObject private var mock: MockController
    @StateObject private var pipeline: LightPipeline
    @StateObject private var explorer = BLEExplorer()
    @StateObject private var cardi: CardiBLEController
    @StateObject private var keepAlive: KeepAlive
    @StateObject private var coordinator: SyncCoordinator

    init() {
        let auth = SpotifyAuth(clientID: AppConfig.spotifyClientID)
        let poller = NowPlayingPoller(auth: auth)
        let mock = MockController()
        let pipeline = LightPipeline(controller: mock, poller: poller)
        let cardi = CardiBLEController()
        let keepAlive = KeepAlive()
        // Created here (not lazily) so Sync mode resumes — and Bluetooth state
        // restoration works — when iOS relaunches the app in the background.
        let coordinator = SyncCoordinator(auth: auth, poller: poller, pipeline: pipeline,
                                          cardi: cardi, keepAlive: keepAlive)
        _auth = StateObject(wrappedValue: auth)
        _poller = StateObject(wrappedValue: poller)
        _mock = StateObject(wrappedValue: mock)
        _pipeline = StateObject(wrappedValue: pipeline)
        _cardi = StateObject(wrappedValue: cardi)
        _keepAlive = StateObject(wrappedValue: keepAlive)
        _coordinator = StateObject(wrappedValue: coordinator)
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
            .environmentObject(keepAlive)
            .environmentObject(coordinator)
        }
        .onChange(of: scenePhase) { _, phase in
            coordinator.scenePhaseChanged(isActive: phase == .active)
        }
    }
}
