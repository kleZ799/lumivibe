import SwiftUI
import AuthenticationServices
import Core

struct NowPlayingView: View {
    @EnvironmentObject private var auth: SpotifyAuth
    @EnvironmentObject private var poller: NowPlayingPoller
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.scenePhase) private var scenePhase
    @State private var signingIn = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if !auth.isConfigured {
                        notice("Spotify Client ID not set yet",
                               "This build has no Spotify Client ID. A new build with it is on the way.")
                    } else if auth.isSignedIn {
                        playing
                    } else {
                        signIn
                    }
                    Text("Build \(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?")")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                    if let error = auth.lastError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding()
            }
            .navigationTitle("Lumivibe")
            .toolbar {
                if auth.isSignedIn {
                    Button("Log out") {
                        poller.stop()
                        auth.signOut()
                    }
                }
            }
        }
        .task { updatePolling() }
        .onChange(of: scenePhase) { _, _ in updatePolling() }
        .onChange(of: auth.isSignedIn) { _, _ in updatePolling() }
    }

    private func updatePolling() {
        if scenePhase == .active && auth.isSignedIn {
            poller.start()
        } else {
            poller.stop()
        }
    }

    private var signIn: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("Connect Spotify so Lumivibe can see what's playing.")
                .multilineTextAlignment(.center)
            Button {
                signingIn = true
                Task {
                    await auth.signIn { url, scheme in
                        try await webAuthenticationSession.authenticate(using: url, callbackURLScheme: scheme)
                    }
                    signingIn = false
                }
            } label: {
                Label("Log in with Spotify", systemImage: "person.crop.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(signingIn)
        }
        .padding(.top, 40)
    }

    private var playing: some View {
        VStack(spacing: 16) {
            Group {
                if let art = poller.artwork {
                    Image(uiImage: art).resizable().scaledToFit()
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(.quaternary)
                        .overlay(Image(systemName: "photo").font(.largeTitle).foregroundStyle(.secondary))
                }
            }
            .frame(width: 260, height: 260)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if let np = poller.nowPlaying, !np.title.isEmpty {
                VStack(spacing: 4) {
                    Text(np.title).font(.title3.bold()).multilineTextAlignment(.center)
                    Text(np.artists.joined(separator: ", ")).foregroundStyle(.secondary)
                    Text(np.album).font(.footnote).foregroundStyle(.secondary)
                }
            }

            SwatchView(extraction: poller.extraction)
                .frame(maxWidth: 320)

            Label(poller.status, systemImage: poller.nowPlaying?.isPlaying == true ? "play.fill" : "pause.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if let last = poller.lastUpdate {
                Text("Updated \(last.formatted(date: .omitted, time: .standard))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private func notice(_ title: String, _ body: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.orange)
            Text(title).font(.headline)
            Text(body).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .padding(.top, 40)
    }
}
