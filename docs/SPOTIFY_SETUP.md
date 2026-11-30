# Spotify setup (checked 2026-11-30)

Rules for Spotify apps in **Development Mode**, read from developer.spotify.com
(quota-modes, apps, redirect_uri, Feb/Jul 2026 changelogs):

- **The app owner must have Spotify Premium.** If Premium lapses, the app stops working.
- Up to **5 users** per app; each must be added under Settings → User Management.
  Other users can log in but get HTTP 403.
- Up to 25 apps per developer account (raised from 1 in July 2026).
- Extended quota is only for organisations, not individuals — Lumivibe stays in dev mode.
- `GET /v1/me/player/currently-playing` is still available in dev mode.
  Its documented scope is `user-read-currently-playing`; we also request
  `user-read-playback-state` (harmless).
- Redirect URI must match exactly. iOS custom schemes are documented
  (lowercase, unique prefix, with a path), so `lumivibe://callback` should be
  accepted — **not yet confirmed**; the dashboard will reject it if not.
- Quota errors: HTTP 429, honour `Retry-After`.

## Steps
1. developer.spotify.com/dashboard → log in → Create app.
2. Name `Lumivibe`, any description, Redirect URI `lumivibe://callback`,
   tick Web API if offered, accept the terms, Save.
3. Settings → User Management → add your own Spotify email.
4. Copy the **Client ID** (not a secret). Never share the Client Secret — PKCE doesn't use it.
