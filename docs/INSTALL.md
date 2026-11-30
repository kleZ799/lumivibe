# Build and install (no Mac)

## 1. Build on GitHub Actions
1. Push this repo to GitHub (a private repo is fine; macOS minutes on private repos
   count against the free quota at a higher rate — a public repo has unlimited minutes).
2. Open **Actions → CI**. Every push runs `core-tests`, then `build-ipa`.
3. When it is green, open the run and download the **Lumivibe-unsigned-ipa** artifact
   (a .zip containing `Lumivibe-build-N.ipa`). Unzip it.

## 2. Sideload with Sideloadly (Windows)
1. Install iTunes and iCloud (the non-Microsoft-Store versions) and Sideloadly.
2. Plug in the iPhone, trust the computer.
3. Drag `Lumivibe-build-N.ipa` into Sideloadly, enter your free Apple ID, Start.
4. On the iPhone: Settings → General → VPN & Device Management → trust your Apple ID.
5. iOS 16+ also needs **Developer Mode**: Settings → Privacy & Security → Developer Mode → On (restart).

Free Apple ID limits: the app expires after **7 days** (re-sign with Sideloadly), and
at most 3 sideloaded apps at once.

## Device test checklist — phase 1
- [ ] CI run is green (both jobs).
- [ ] Artifact downloads and Sideloadly installs it without errors.
- [ ] App launches and shows "Lumivibe", a coloured square and "Core 0.1.0 · phase 1 shell".
- [ ] Tapping **Fade demo colour** fades the square smoothly over about 1 second.
- [ ] Spotify keeps playing normally while the app is open (it should not touch audio yet).

## Device test checklist — phase 2 (Spotify)
- [ ] App opens on a "Log in with Spotify" screen (or "Client ID not set" if the build has no ID).
- [ ] Tapping **Log in with Spotify** shows an iOS prompt, then the Spotify login page.
- [ ] After approving, the app returns and shows the song.
- [ ] Album art, title, artist and album match what Spotify is playing.
- [ ] Skipping a track updates the screen within about 3 seconds.
- [ ] Pausing in Spotify shows "Paused in Spotify".
- [ ] Closing and reopening Lumivibe keeps you logged in (tokens are in the Keychain).
- [ ] **Log out** returns to the login screen.
- [ ] Spotify playback is never interrupted by Lumivibe.
- [ ] If you see "403", check Premium and User Management on the Spotify dashboard.

## Device test checklist — phase 3 (colour)
- [ ] Under the album art there is a colour bar with a hex code (e.g. `#E8341C`).
- [ ] The colour clearly matches the main vivid colour of the cover.
- [ ] Skipping songs makes the bar **fade** to the new colour over about 1 second (no jump).
- [ ] A black-and-white or very grey cover shows "warm white (no strong colour)".
- [ ] A dark cover with a small bright logo picks the logo's colour, not black.
- [ ] Small chips under the bar show the palette; the outlined one is the chosen colour.
- [ ] Note any covers where the colour looks wrong (song name + what you expected).

## Device test checklist — phase 4 (mock lights + Bluetooth explorer)
- [ ] Faded covers that showed warm white before now show a colour ("faded cover, boosted").
- [ ] Real black-and-white covers show "lights off" (black).
- [ ] **Lights** tab: turn on Sync. "Now sending" follows the Now Playing colour with a 1 s fade.
- [ ] "Writes in last second" never goes above 10, and drops to 0 once the colour settles.
- [ ] **Bluetooth** tab: first tap on Start scanning asks for Bluetooth permission → Allow.
- [ ] With Cardi Magic fully closed and the car lights on, the controller shows up in the list.
- [ ] Tap it → Connect (read-only) → services and characteristics appear.
- [ ] Read all values works; no ⚠️ item has a Read button.
- [ ] Copy report → paste it to Claude.
- [ ] Disconnect, then open Cardi Magic: it can connect to the lights normally.

## Device test checklist — Cardi colour test (build 10+)
- [ ] Car lights on, Cardi Magic swiped away.
- [ ] Bluetooth tab → Cardi colour test → tick "Cardi Magic is closed…" → Scan.
- [ ] `ATW-FWD-A554` appears → tap it → status says "Ready".
- [ ] Red / Green / Blue / Off each change the car lights (write down which work).
- [ ] Disconnect → Cardi Magic connects and works normally afterwards.

## Device test checklist — phase 5 (real lights, build 11+)
- [ ] Car lights on, Cardi Magic swiped away.
- [ ] Bluetooth tab → Cardi colour test → Find controller → tap ATW-FWD-A554 → Status "Ready".
- [ ] Red, Green, Blue, White each change the car lights.
- [ ] Black: note what happens (lights off? stays the same?) — Cardi Magic never sends black.
- [ ] Lights tab → "Car lights" → Connect to saved controller → Ready → turn on Sync with music.
- [ ] The car lights follow the song colours and fade smoothly on track changes.
- [ ] "Writes in last second" never shows more than 10.
- [ ] Disconnect → Cardi Magic connects and works normally.

## Device test checklist — phase 6 (background, build 12+)
Background behaviour can only be checked on the phone — none of this is verified yet.
- [ ] Lights tab → Sync (green). Play Spotify. Lights follow the music.
- [ ] Lock the phone: lights keep changing on track changes (allow ~3 s).
- [ ] Switch to another app (e.g. Maps): lights keep changing.
- [ ] Spotify never pauses or skips when you tap Sync or Handoff.
- [ ] CarPlay (if used) still shows Spotify as Now Playing, not Lumivibe.
- [ ] Turn the car off, wait 1 minute, turn it on: Lumivibe reconnects by itself within ~30 s.
- [ ] Phone call during Sync: after the call the lights keep syncing.
- [ ] Tap **Handoff** → open Cardi Magic: it connects and works. Lumivibe does not grab the lights back.
- [ ] Force-quit Lumivibe while in Sync, reopen it: it resumes Sync by itself.
- [ ] Battery: note % used per hour of driving with Sync on.
