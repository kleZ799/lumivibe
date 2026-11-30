# BLE safety rules (non-negotiable)

1. Write **only** to the characteristic confirmed as the colour characteristic.
   Candidate: FFE0/FFE2 (see CARDI_CONTROLLER.md) — used only by the supervised test until confirmed.
   Its UUID is unknown until captured on the real device (phase 5).
2. Never write to firmware / OTA / DFU or any unknown characteristic. The BLE
   Explorer is **read-only**: scan, list, read — no write UI at all.
3. At most **10 writes per second** (hard cap in `WriteGate`), and only when the
   encoded packet changes.
4. No packet format is guessed. `PacketProfile.mock` is for tests and the
   MockController only. A real profile is added only from captured data.
5. The controller allows one connection. **Handoff** mode must fully disconnect:
   cancel the connection, stop scanning, disable auto-reconnect.
