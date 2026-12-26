# Floorp (Firefox fork)

Browser: **Floorp** (AUR `floorp-bin`). Profile-based configuration.

> **Note**: `floorp.overrides.cfg` is inert — Floorp 156+ dropped the cfg loader. Prefs live in the profile's `user.js`.

## Configuration

Active profile: `~/.floorp/7r0gw7l8.default-default/user.js` (39 prefs).

| Feature | Pref / Notes |
|---------|-------------|
| Vertical Tabs | `sidebar.verticalTabs = true`. Toggle sidebar with Ctrl+B. |
| Session Restore | Restores tabs after restart/crash. Tabs load on click (`restore_on_demand`). |
| Ctrl+Tab | MRU tab order (`ctrlTab.recentlyUsedOrder`). |
| Close warning | Warns on close of multi-tab / quit (`tabs.warnOnClose*`). |
| Container Tabs | Disabled (`privacy.userContext.enabled = false`). |
| Font | Ubuntu (serif/sans-serif) + Ubuntu Mono |
| WebGL | Always enabled (`webgl.force-enabled`, `webgl.enable-webgl2`). |
| Hardware Video | VA-API decode (Intel). AV1 forced off — Tiger Lake has no hw AV1. |
| Telemetry | Disabled (`toolkit.telemetry.enabled = false`). |

Apply: edit `user.js`, restart Floorp. Managed by chezmoi on new machines.

## Spell-check dictionaries

Installed in the profile: Arabic (`ar@dictionaries.addons.mozilla.org`), French
(`fr-dicollecte@dictionaries.addons.mozilla.org`), German
(`de-DE@dictionaries.addons.mozilla.org`).

## Extensions

Installed via extension manager / AMO. State lives in `extensions.json` / `storage.js` in the profile.

| Extension | Version | Purpose / Config |
|-----------|---------|------------------|
| uBlock Origin | 1.78.2 | Ad/tracker blocker. Filters: EasyList, EasyPrivacy, Peter Lowe, uBlock filters, Annoyances. Custom: `\|\|googletagmanager.com^`, `\|\|google-analytics.com^`. No cosmetic exceptions. |
| SponsorBlock | 6.1.7 | Skip YouTube sponsors/intros/outros/interactions. Auto-skip on. `→` skip, `←` back. |
| Bitwarden | 2026.11.2 | Password manager. Vault timeout: never (lock with system). Auto-fill on load. Base-domain URI match. TOTP auto-copy. Biometric unlock. |
| Unhook | 1.6.9 | YouTube cleanup. Hide: shorts, related, comments, live chat, playlists, shelf, "watch next", "more from", "people also watched". Force theater mode, disable autoplay. |
| Auto Tab Discard | 0.7.7 | Discard tabs after 10 min idle. Whitelist: pinned, audio, forms, `*://mail.*`, `*://calendar.*`, `*://github.com/*`. Restore on click. |
| Gemini Voyager | 2.4.5 | Google Gemini sidebar panel (Ctrl+Shift+Y). Auto-hide on blur. Context menu "Send to Gemini". Streaming. |
| LanguageTool | 11.3.1 | Grammar & style checker. Inline suggestions in text fields. |
| OpenCode Browser | 0.20.2 | Firefox companion for the `@vymalo/opencode-browser` OpenCode plugin. Drives real tabs through the localhost bridge (`ws://127.0.0.1:4517`); connect its dashboard with the token from `~/.local/state/opencode-browser/bridge.json`. Profile XPI: `opencode-browser@vymalo.com.xpi`. See [OpenCode docs](opencode.md#browser-bridge--firefox-extension). |
| Nord | 3.0 | Active Floorp theme (built-in alternate themes disabled). |

Spell-check dictionaries installed: Arabic (`ar`), French (`fr-dicollecte`), German (`de-DE`).

Obscuro is **not currently installed** in the Floorp profile (only
`browser-extension-data/obscuro*` state remains); its source and built XPI are
still in the repo at `scripts/obscuro/` (`scripts/obscuro/obscuro-custom.xpi`).
See [Screen-share masking](#screen-share-masking).

### Screen-share masking

Local Obscuro build masks emails, phone numbers, tokens, IPs, password fields
and `data-sensitive` elements during screen shares. The source and built XPI
live in the repo at `scripts/obscuro/` (built by `scripts/obscuro/update.sh`;
XPI committed at `scripts/obscuro/obscuro-custom.xpi`). It is not currently
loaded in the active Floorp profile; `user.js` still has
`xpinstall.signatures.required=false` and `extensions.autoDisableScopes=0` so
the unsigned XPI can be loaded again (profile `extensions/` copy or
`about:debugging`).

### Repo files

- `dot_config/floorp/floorp/floorp.overrides.cfg` — **reference only** (inert; kept for history).
- Profile `user.js` is machine-local (installed via profile setup, not tracked in repo).