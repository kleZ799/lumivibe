# Cardi K6 controller — what we know

## Report 1 (2026-11-30, BLE Explorer, build 8)

**Device not yet confirmed.** The strongest device in the car was:

- `ATW-FWD-A554`, RSSI −48, advertises services `AF30`, `FFF0`, `FEE7`,
  manufacturer data `7F 68 88 A0 76 49 E6 E3 09 68`.

GATT of the device the explorer connected to (assumed the same one; the report
said "Not connected" because the link had dropped before Copy report — fixed later):

| Service | Characteristic | Properties |
|---|---|---|
| `FFE0` | `FFE1` | writeNoResp, notify |
| `FFE0` | `FFE2` | writeNoResp, notify |
| `0000FF10-…-00805F9B34FB` | `0000FF11-…` | writeNoResp, notify |
| `0000FF10-…-00805F9B34FB` | `0000FF12-…` | writeNoResp, notify |

Observations:
- Nothing is readable, so the explorer can't learn more by reading.
- Four write-capable characteristics. **Which one is the colour characteristic is
  unknown**, and one of the others could be a vendor OTA/settings channel.
- No known DFU/OTA UUID matched the deny-list, which does **not** prove they are safe.

## Still unknown (phase 5 is blocked on these)
1. Confirmed device name.
2. Which characteristic Cardi Magic writes colours to.
3. Exact bytes for a colour (and for off/brightness, if separate).
4. Whether Cardi Magic sends an init/handshake first or enables notify.

These must come from a capture of Cardi Magic's own traffic — never from guessing.

## Candidate protocol (from open-cardi, NOT yet confirmed on K6)
Source: github.com/harshmandan/open-cardi (MIT) + harsh.ink/blog/reverse-engineering-cardi-tech,
reverse-engineered from Cardi Tech on K3/K4 kits.

Fingerprint match with our controller: advertises `FFF0`; GATT `FFE0` → `FFE2`
(write without response) and `FFE1` (notify).

| Command | Bytes | Used by Lumivibe? |
|---|---|---|
| Solid colour | `ED 49 R G B E9` (no checksum; brightness baked into RGB) | yes — test screen only |
| Master on / off | `ED F0 00 00 00 E9` / `ED 0F 00 00 00 E9` | no |
| Zone select | `FE <zone> EF` (kit remembers it) | no |
| Handshake queries | `3C AA AA 3D`, `0E AA E0` | no |
| Factory reset | `F1 F2 F3 F4 F5 F6` | **never** |

Other notes from the source:
- Vendor app waits ~150 ms between writes → we use 0.15 s minimum.
- Kit may drop the link after ~10 s idle; a keep-alive re-send every ~8 s may be needed (phase 6).
- A large ATT MTU (131) locked up a K3 from Chrome. iOS negotiates MTU itself and
  Cardi Magic (an iOS app) works, so this is expected to be fine on iPhone — watch for it.
- A TI OAD (firmware) service may exist on some kits; it is on our deny-list.

## Supervised test (build 10+)
Bluetooth tab → **Cardi colour test**. Lists only FFF0 devices, discovers only FFE0/FFE2,
sends only the four fixed packets Red/Green/Blue/Off, ≥0.15 s apart, no notify, no reconnect.
**Result of the open-cardi test (2026-11-30, build 10): packets were sent ("Sent … → FFE2" in the log) but the lights did not react to Red, Green, Blue or Off. The open-cardi colour command alone does NOT work on this K6. Per the agreed rule, no other candidate packets will be tried; the real format must come from a capture of Cardi Magic.**

## ✅ Captured protocol (2026-11-30, iPhone Bluetooth log of Cardi Magic)
Source: Apple Bluetooth logging profile + sysdiagnose, `bluetoothd-hci-latest.pklg`,
decoded on the user's PC (scratch parser; only ATT traffic to the controller was read).

- Controller address `76:49:E6:E3:09:68` (also inside the ATW-FWD-A554 advert) → **ATW-FWD-A554 confirmed**.
- GATT: `FFE0` (handles 0x0002–0x0008) → `FFE1` (h 0x0004), `FFE2` (h 0x0007), props 0x14 (writeNoResp + notify); `FF10` (0x000A–0x0010).
- Cardi Magic writes **only** `FFE2` with **Write Command (0x52, no response)**. It never wrote FFE1/FF11/FF12,
  never enabled notifications, sent no handshake. The controller asked for MTU 512, iOS answered 185.
- All commands are **ASCII text**:

| Command | Example (ASCII) | Bytes | Seen as |
|---|---|---|---|
| Colour | `<06ff0000>` | `3C 30 36 66 66 30 30 30 30 3E` | presets + colour wheel (268×), lowercase hex RRGGBB |
| Power? | `<0701>` / `<0700>` | `3C 30 37 30 31 3E` / `… 30 30 3E` | first write after connect / last write before off (meaning inferred) |
| Brightness? | `<020006>`…`<020009>` | `3C 30 32 30 30 30 39 3E` | slider moves (range not fully known) |

- Preset colours seen: `ff0000`, `00ff00`, `0000ff`, `ffff00`, `ff00ff`, `ffffff`.
- Colour-wheel drags were sent every ~17 ms (~60/s) and accepted; Lumivibe still caps at 10/s.
- `<06000000>` (black) was never sent by Cardi Magic — verify on device before relying on it.

Lumivibe uses **only the colour command**. Power and brightness commands are not used.
