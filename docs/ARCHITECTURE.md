# Architecture

## Core (Swift package, pure logic, unit-tested on macOS)
| Type | Purpose | Phase |
|---|---|---|
| `RGB`, `HSV` | Colour types and conversion | 1 |
| `NowPlaying`, `NowPlayingParser` | Parse `/v1/me/player/currently-playing`, pick art URL | 1 |
| `PollingPolicy` | 2.5 s playing / 10 s paused / 15 s idle; honours `Retry-After` | 1 |
| `ColorSmoother` | ~1 s smoothstep fade, retarget without jumps | 1 |
| `PacketProfile`, `LightCommandEncoder` | Template-driven colour → bytes | 1 (real profile: 5) |
| `WriteGate` | Dedupe + ≤10 writes/s | 1 |
| `ColorExtractor` | 64×64, drop v<0.2 / s<0.25, k-means k=5 (fixed-seed k-means++), best = population × saturation, saturation ×1.3, brightness clamped to 0.55…0.9, if <3% colourful pixels a second pass (v≥0.15, s≥0.10, ≥1.5% of pixels) picks a faded colour and lifts saturation to ≥0.55; lights off (black) only if that fails too — user chose off over warm white | 3 |

## App
`SpotifyAuth` (2), `NowPlayingPoller` (2), `LightController` protocol with
`MockController` (4) and `CardiBLEController` (5), `BLEExplorer` (4), `KeepAlive` (6),
SwiftUI screens.

## Data flow (target)
Poller → NowPlaying → (art URL changed?) download → ColorExtractor → ColorSmoother
→ LightCommandEncoder → WriteGate → LightController.

## Phase 2 (Spotify)
- Core `PKCE`, `SpotifyAuthRequests`, `SpotifyCallback`, `SpotifyTokens` — pure, unit-tested.
- App `SpotifyAuth` — login via SwiftUI `WebAuthenticationSession` (no URL-type
  registration needed), token exchange/refresh, tokens in the Keychain
  (`AfterFirstUnlockThisDeviceOnly`). A 400/401 on refresh logs you out.
- App `NowPlayingPoller` — foreground-only for now; 401 → refresh once and retry;
  429 → `Retry-After`; art re-downloaded only when the URL changes.
- Client ID lives in `App/Config/AppConfig.swift` (not a secret).

## Phase 4 (Bluetooth groundwork)
- Core `BLESafety` — deny-list of firmware/OTA/DFU UUIDs (Nordic, TI, Silabs, Dialog, Telink).
- App `BLEExplorer` — scan, connect, discover, **read only**. Contains no `writeValue`,
  `setNotifyValue` or descriptor writes. Flagged characteristics are not even read.
  No auto-reconnect. "Copy report" produces text to send back for phase 5.
- App `LightController` protocol + `MockController` (records packets, no Bluetooth).
- App `LightPipeline` — extraction → `ColorSmoother` (1 s) → `LightCommandEncoder`
  → `WriteGate` (≤10/s, changes only) → controller. 20 Hz tick, foreground only for now.

## Phase 6 (background, reconnect, handoff)
- `UIBackgroundModes`: `audio`, `bluetooth-central`.
- `KeepAlive` — AVAudioEngine looping a silent buffer; session `.playback` + `.mixWithOthers`
  (never pauses Spotify, never becomes Now Playing / takes over CarPlay). Restarts after
  interruptions. Runs **only in Sync mode**.
- `SyncCoordinator` — modes **Sync** / **Handoff**, persisted in UserDefaults.
  - Sync: pipeline → Cardi, `autoReconnect = true`, connect to the saved controller,
    keep-alive on, Spotify polled in background too.
  - Handoff: pipeline off, `autoReconnect = false`, scan stopped, connection + pending
    connection cancelled, keep-alive off. Spotify polled only in the foreground.
  - Created at app launch, so if iOS relaunches the app in Sync mode it resumes.
- `CardiBLEController` — restore identifier `com.lumivibe.cardi.central`; `willRestoreState`
  re-adopts the controller (or cancels it in Handoff); after a drop in Sync it queues a
  pending connect (no timeout) so it reconnects when the car is back.
- `LightPipeline` resends the current colour whenever the controller becomes ready again.
