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
| `ColorExtractor` | 64×64, HSV filter, k-means, scoring, B/W fallback | 3 |

## App
`SpotifyAuth` (2), `NowPlayingPoller` (2), `LightController` protocol with
`MockController` (4) and `CardiBLEController` (5), `BLEExplorer` (4), `KeepAlive` (6),
SwiftUI screens.

## Data flow (target)
Poller → NowPlaying → (art URL changed?) download → ColorExtractor → ColorSmoother
→ LightCommandEncoder → WriteGate → LightController.
