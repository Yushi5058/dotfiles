# OpenCode

[OpenCode](https://opencode.ai) v2 configuration: plugins, OpenRouter routing,
browser automation bridge, and global agent behavior.

## Files (chezmoi-managed unless noted)

| Repo source | Target | Purpose |
|---|---|---|
| `dot_config/opencode/opencode.jsonc` | `~/.config/opencode/opencode.jsonc` | Plugins, OpenRouter provider, agent colors |
| `dot_config/opencode/tui.jsonc` | `~/.config/opencode/tui.jsonc` | TUI theme (`nord`), mouse, notifications, keybinds (`ctrl+p` commands, `ctrl+a` agents, `ctrl+m` models, `ctrl+t` themes) |
| `dot_config/opencode/private_cli.json` | `~/.config/opencode/cli.json` (0600) | CLI theme/diff/session/animations |
| `dot_config/opencode/AGENTS.md` | `~/.config/opencode/AGENTS.md` | Global behavior: caveman mode active by default (full), branch/PR workflow |
| `dot_config/opencode/private_plugins/caveman/` | `~/.config/opencode/plugins/caveman/` | Local caveman plugin |
| `dot_config/opencode/skills/<name>/SKILL.md` | `~/.config/opencode/skills/<name>/SKILL.md` | All managed skills (workflow + vendored + fetched, see Skills) |
| `dot_agents/skills/symlink_<name>` | `~/.agents/skills/<name>` | Symlinks for locally-sourced skills (`impeccable`, `discord-bot-architect`, `find-skills`) so legacy `.agents` paths still resolve |

Ignored / never committed (see `.chezmoiignore`): `opencode.json` (legacy),
`service.json`, `node_modules`, `package-lock.json`, `*.backup-*`. OpenCode's
own auth/state lives under `~/.local/share/opencode/` and
`~/.local/state/opencode-browser/` — not managed by chezmoi.

## Plugins

`opencode.jsonc` lists OpenCode V2 plugins; npm packages are fetched on demand
into `~/.cache/opencode/npm/`:

| Plugin | Version | Purpose |
|---|---|---|
| `@yushi_61/opencode-discord-presence` | npm latest | Discord Rich Presence, V2-compatible fork; source at `github.com/Yushi5058/opencode-discord-presence` (GitHub owner `Yushi5058`, npm scope `@yushi_61`) |
| `@slkiser/opencode-quota` | `6.3.0` pinned | Quota/usage display |
| `@vymalo/opencode-browser` | `0.20.3` pinned | Browser automation tools + localhost WebSocket bridge |
| `@wakatime/opencode-wakatime` | `1.0.0` pinned | WakaTime coding-activity tracking |

Restart OpenCode after editing the plugin list (plugins are loaded at startup;
live log shows `loading plugin id=@vymalo/opencode-browser@0.20.3`).

## Browser bridge + Firefox extension

`@vymalo/opencode-browser` gives the agent `browser_*` tools in a real browser
and hosts a localhost WebSocket bridge; the companion Firefox/Floorp extension
dials out to it. Browser extensions cannot host servers, so the plugin is the
server and the extension is the client.

| Piece | Value |
|---|---|
| Bridge | `ws://127.0.0.1:4517` (bind loopback only) |
| Bridge state | `~/.local/state/opencode-browser/bridge.json` (0600): `{"port":4517,"token":"<generated secret>"}` |
| Token | Generated on first run and persisted in `bridge.json`; paste it into the extension dashboard. Never commit it |
| Firefox extension | **OpenCode Browser** (`opencode-browser@vymalo.com`), installed in Floorp profile `~/.floorp/7r0gw7l8.default-default/extensions/opencode-browser@vymalo.com.xpi` (installed v0.20.2; plugin pinned 0.20.3) |
| Extension source | [ADORSYS-GIS/lightbridge-opencode-toolbeit releases](https://github.com/ADORSYS-GIS/lightbridge-opencode-toolbeit/releases) (`opencode-browser-extension-<version>-firefox.zip` / `-chrome.zip`) |

### Connect / verify

1. Open the extension's dashboard in Floorp (OpenCode Browser toolbar button).
2. Set **bridge URL** `ws://127.0.0.1:4517` and **token** from
   `~/.local/state/opencode-browser/bridge.json`; connect.
3. Verify bridge/listener and logs:
   ```bash
   jq '{port, has_token: (.token | length > 0)}' ~/.local/state/opencode-browser/bridge.json
   ss -ltn | grep 4517
   grep -E 'browser_broker_listening|browser_agent_connected|browser_bridge_token' \
     ~/.local/share/opencode/log/opencode.log | tail -5
   ```
   Expected: `browser_broker_listening host=127.0.0.1 port=4517`, then
   `browser_agent_connected id=… client=opencode-plugin`.

### Behavior

- Tools are `page` (observe: snapshot, text, html, attribute, query, tabs,
  targets, screenshot) and `control` (drive: open, navigate, click, type,
  scroll, press key, …) by default; `debug` tools are **off** unless opted in.
  Current config uses plugin defaults with no `options` override. Options can
  be passed as `{"package":"@vymalo/opencode-browser","options":{...}}` (see
  package README for `port`, `token`, `groups`, `executor`, `screenshotDir`,
  `timeoutMs`).
- Tabs are organized in named **groups**; screenshots go to
  `.opencode/browser/<group>/…png` relative to the project.
- Firefox uses the content-script executor (CDP-only features such as full
  page/viewport differ on Firefox); `executor: "auto"` chooses.
- Control is released by `browser_release` or when OpenCode exits.
- **Security**: loopback + token only; the extension drives your real Floorp
  profile — a dedicated/throwaway profile is safer for heavy automation. Keep
  the token file private; never put it in the repo or a commit.
- Update both sides together when bumping the plugin: bump
  `@vymalo/opencode-browser@<version>` in `opencode.jsonc` and install the
  matching extension release (installed XPI is 0.20.2 vs plugin 0.20.3).

## OpenRouter provider

`opencode.jsonc` sets OpenRouter attribution headers
(`HTTP-Referer: https://github.com/Yushi5058/dotfiles`, `X-Title: opencode`).
Global privacy is configured on openrouter.ai (`settings/privacy`); per-request
overrides go under `"body"`.

Opt-in cheap endpoint routing is defined as a model variant on
`deepseek/deepseek-v4.1-flash-1214`:

```jsonc
"models": {
  "deepseek/deepseek-v4.1-flash-1214": {
    "variants": [
      { "id": "cheap", "body": { "provider": { "sort": "price", "allow_fallbacks": true } } }
    ]
  }
}
```

Default routing stays untouched (cheapest hosts serve fp4/mxfp4 quants that
hurt tool calling); pick it per session with the `:cheap` variant.

## Agents & skills

Agent colors use the Nord palette (`build` `#bf616a`, `plan` `#ebcb8b`,
`general` `#88c0d0`, `explore` `#8fbcbb`). Global instructions live in
`AGENTS.md` (caveman mode + PR workflow).

All skills are vendored under `dot_config/opencode/skills/` and deployed to
`~/.config/opencode/skills/`; `tests/unit/skills.sh` validates frontmatter
(name = directory, description with a `Use when` trigger, ≥2 `##` sections, no
credential-shaped strings).

| Skill | Source | Purpose |
|---|---|---|
| `chezmoi-workflow`, `dual-host-pr`, `nvim-config`, `secrets-hygiene`, `verify-claims` | repo custom | Dotfiles/PR/Neovim/security/verification workflows |
| `impeccable` | local `.agents` (v4.13.16; symlinked) | Frontend design, audit, polish, motion, UX copy |
| `discord-bot-architect` | local `.agents` (Apache-2.0; symlinked) | Discord.js / Pycord production bots |
| `find-skills` | local `.agents` (symlinked) | Discover/install skills from skills.sh |
| `csharp-expert` | `dotnet/skills` (skills.sh) | C#/.NET routing and specialists |
| `vercel-react-native-skills` | `vercel-labs/agent-skills` (skills.sh) | React Native / Expo performance and patterns |
| `security-audit` | `cloudflare/security-audit-skill` (skills.sh) | Security reviews, diff/unit audits, pen-test workflow |
| `python-testing-patterns` | `wshobson/agents` (skills.sh) | pytest fixtures, mocking, TDD patterns |

Locally-sourced skills keep `~/.agents/skills/<name>` working via relative
symlinks managed in `dot_agents/skills/symlink_*`; `impeccable`'s script
fallback path therefore still resolves. Fetched skills are copied into the
repo (no `.agents` copy).

## Quick audit commands

```bash
diff -u ~/.config/opencode/opencode.jsonc dot_config/opencode/opencode.jsonc
jq -r '.plugins[]' ~/.config/opencode/opencode.jsonc
ls ~/.config/opencode/skills/
ls ~/.floorp/7r0gw7l8.default-default/extensions/opencode-browser@vymalo.com.xpi
```
