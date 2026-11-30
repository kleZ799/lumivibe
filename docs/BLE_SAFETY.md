# BLE safety rules (non-negotiable)

1. Write **only** to the characteristic confirmed as the colour characteristic.
   **Confirmed by capture: service FFE0 / characteristic FFE2, write without response**
   (see CARDI_CONTROLLER.md). `CardiBLEController` only discovers FFE0/FFE2.
2. Never write to firmware / OTA / DFU or any unknown characteristic. The BLE
   Explorer is **read-only**: scan, list, read — no write UI at all.
3. At most **10 writes per second** (hard cap in `WriteGate`), and only when the
   encoded packet changes.
4. No packet format is guessed. The only real packet Lumivibe sends is the colour
   command `<06rrggbb>`, copied byte-for-byte from Cardi Magic's captured traffic.
   `CardiProtocol.isAllowedPacket` blocks anything else (power, brightness, unknown).
5. The controller allows one connection. **Handoff** mode must fully disconnect:
   cancel the connection, stop scanning, disable auto-reconnect.
