# Build and install (no Mac)

## 1. Build on GitHub Actions
1. Push this repo to GitHub (a private repo is fine; macOS minutes on private repos
   count against the free quota at a higher rate — a public repo has unlimited minutes).
2. Open **Actions → CI**. Every push runs `core-tests`, then `build-ipa`.
3. When it is green, open the run and download the **Lumivibe-unsigned-ipa** artifact
   (a .zip containing `Lumivibe-unsigned.ipa`). Unzip it.

## 2. Sideload with Sideloadly (Windows)
1. Install iTunes and iCloud (the non-Microsoft-Store versions) and Sideloadly.
2. Plug in the iPhone, trust the computer.
3. Drag `Lumivibe-unsigned.ipa` into Sideloadly, enter your free Apple ID, Start.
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
