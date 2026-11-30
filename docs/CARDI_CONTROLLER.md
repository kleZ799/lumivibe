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
