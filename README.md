# Lumivibe

iPhone app that syncs a car's ambient lights (Cardi "K6 shadow" kit) to the album
art of whatever is playing on Spotify.

- iPhone only, iOS 17+, Swift / SwiftUI / CoreBluetooth, no third-party dependencies.
- No Mac needed: GitHub Actions builds an **unsigned .ipa**; you sign and install it
  with **Sideloadly** and a free Apple ID.

## Status

| Phase | What | State |
|---|---|---|
| 1 | Repo, XcodeGen project, Core package + tests, CI → unsigned .ipa | **done — CI green, runs on iPhone (2026-11-30)** |
| 2 | Spotify login (PKCE) + Now Playing | **done — login + song confirmed on iPhone (2026-11-30)** |
| 3 | Colour extraction + swatch | **done — colours confirmed on iPhone (2026-11-30)** |
| 4 | BLE Explorer + MockController | **done — explorer + mock tested; controller report received** |
| 5 | Real Cardi controller (format captured from Cardi Magic) | **done — car lights follow the music (2026-11-30, build 11)** |
| 6 | Background keep-alive, auto-reconnect, Handoff mode | **code written — waiting for in-car test** |
| 7 | Polish | not started |

## Layout

```
project.yml              XcodeGen spec (the .xcodeproj is generated, never committed)
App/                     SwiftUI app target
Core/                    Swift package: pure logic + unit tests (runs on macOS)
.github/workflows/ci.yml Tests, then builds the unsigned .ipa
docs/                    Architecture, safety rules, install + device test checklist
```

## Getting the app onto your phone

See [docs/INSTALL.md](docs/INSTALL.md).

## Safety

The light controller must never be put at risk. Read [docs/BLE_SAFETY.md](docs/BLE_SAFETY.md)
before touching any Bluetooth code.
