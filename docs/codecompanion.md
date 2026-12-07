# CodeCompanion — Gemini web proxy + OpenCode

AI in Neovim via [codecompanion.nvim](https://github.com/olimorris/codecompanion.nvim):
Gemini web chat/inline through the local OpenAI-compatible proxy at
`http://localhost:8100/v1` (auth cookies harvested automatically from Floorp),
plus OpenCode over ACP for agentic code writing. See
[gemini-proxy.md](gemini-proxy.md) for proxy internals.

Spec lives in `dot_config/nvim/lua/core/plugins/codecompanion.lua` (lazy.nvim, pinned `^19.0.0`).

## Components

| Piece | Path | Role |
|---|---|---|
| Wrapper | `~/.local/bin/start-gemini-proxy` | Snapshots Floorp `cookies.sqlite`, extracts `__Secure-1PSID`/`__Secure-1PSIDTS` + full auth jar, execs the proxy |
| Launcher | `~/.local/share/gemini-proxy-launcher.py` | Starts stock `gemini-web-api`, injects the Floorp jar (upstream only reads Chrome) and the account's real model list |
| Service | `~/.config/systemd/user/gemini-web-proxy.service` | Runs the wrapper, `Restart=on-failure`, `RestartSec=5` |
| Proxy | `uv run --with git+https://github.com/FarisHijazi/gemini-web-api` | OpenAI-compatible server on `127.0.0.1:8100` |

```bash
systemctl --user status gemini-web-proxy      # check
systemctl --user restart gemini-web-proxy     # restart (re-reads Floorp cookies)
journalctl --user -u gemini-web-proxy -f      # logs
```

Cookies are re-read from Floorp on every service start — after re-logging into
gemini.google.com in Floorp, just `systemctl --user restart gemini-web-proxy`.

## Requirements

- Floorp logged into `gemini.google.com` (Google AI Pro / Neon subscription).
- `uv`, `python3` installed.
- `plenary.nvim` (declared as a dependency; installed automatically).
- No real API key — the proxy accepts any value (`dummy-key`).

## Adapter

The `gemini_web` adapter extends the built-in `openai_compatible`:

```lua
adapters = {
  http = {
    gemini_web = function()
      return require("codecompanion.adapters").extend("openai_compatible", {
        formatted_name = "Gemini Web",
        env = {
          url = "http://localhost:8100/v1",
          chat_url = "/chat/completions",
          models_endpoint = "/models",
          api_key = "dummy-key", -- proxy needs no real key
        },
        schema = {
          model = {
            default = "gemini-neon",
            choices = { "gemini-neon", "gemini-4-hydrogen", "gemini-carbon", "gemini-auto" },
          },
        },
      })
    end,
  },
},
```

URL is built as `url + chat_url` → `http://localhost:8100/v1/chat/completions`.

| `env` key | Value | Purpose |
|---|---|---|
| `url` | `http://localhost:8100/v1` | Base URL (includes `/v1`) |
| `chat_url` | `/chat/completions` | Appended for chat/inline requests |
| `models_endpoint` | `/models` | Appended for the model picker |
| `api_key` | `dummy-key` | Sent as `Authorization: Bearer …` |

Default adapter for both interactions:

```lua
interactions = {
  chat = { adapter = "gemini_web" },
  inline = { adapter = "gemini_web" },
},
```

## Models

Live account slugs (from `/v1/models`, verified end-to-end):

| Slug | Notes |
|---|---|
| `gemini-neon` | **Default** — Neon tier |
| `gemini-4-hydrogen` | |
| `gemini-carbon` | |
| `gemini-auto` | Google picks per prompt |

The upstream proxy ships a static `gemini-3-*` list that this account does *not*
serve (such requests silently fall back to Google's default) — the launcher
replaces `list_public_models()` with the real set above. If the subscription's
model set changes, update the list in `gemini-proxy-launcher.py`.

Swap per-request without editing config:

```
:CodeCompanionChat adapter=gemini_web model=gemini-4-hydrogen
```

`choices` pins the model list so the adapter never calls `models_endpoint` on open.

## OpenCode adapter (code writing)

The same plugin also drives [OpenCode](https://opencode.ai) — the free-tier CLI
agent — over the Agent Client Protocol. CodeCompanion ships a built-in ACP
adapter that spawns `opencode acp`; no extra plugin needed.

| Keys | Mode | Action |
|---|---|---|
| `<leader>ao` | n, v | Chat with the **OpenCode** adapter (writes code, edits buffers) |

The ACP adapter is registered under `adapters.acp.opencode` (config default) and
is picked by name — `:CodeCompanionChat adapter=opencode`. Everything else
(chat buffer, `<leader>ga` context, inline) works the same as with `gemini_web`.

### Division of labor

| Task | Tool | Why |
|---|---|---|
| Writing / refactoring code | OpenCode (`<leader>ao`) | Free tier, agentic edits, tool use |
| Chat, questions, copy-paste | Gemini web (`<leader>ac`) | Neon tier, fast answers |
| **Review before push** | Gemini Neon via `git review` | Second pair of eyes on OpenCode's output |

Workflow: OpenCode writes the code → `git review` sends the pending diff to
`gemini-neon` for a senior-engineer review → fix findings → `git push`
(triggers the same review automatically — see below).

## Pre-push review gate

`git review` (`~/.local/bin/git-review`) sends the pending diff to the local
proxy and prints a severity-ordered review. The `pre-push` hook
(`~/.config/git/templates/hooks/pre-push`, wired via `init.templatedir` —
symlink manually into already-existing repos) runs it before every push and
asks `[Y/n]` before the push lands.

```bash
git review              # staged → commits ahead of upstream → working tree
git review --pre-push   # what the hook runs
```

| Env | Effect |
|---|---|
| `GEMINI_REVIEW=0` | Skip the review |
| `GEMINI_REVIEW_MODEL` | Override model (default `gemini-neon`) |
| `GEMINI_PROXY_URL` | Endpoint override — **loopback only**, enforced |
| `GIT_REVIEW_MAX_LINES` | Diff cap (default 3000; truncation is flagged in the prompt) |

Fails open: dead proxy, missing deps, or non-interactive push → push proceeds.
`git push --no-verify` skips it entirely. Agent/CI pushes (non-tty) are never
blocked. Note the diff travels as plain HTTP to `127.0.0.1` — the guard refuses
any non-loopback `GEMINI_PROXY_URL`.

## Keymaps

| Keys | Mode | Action |
|---|---|---|
| `<leader>ac` | n, v | Toggle chat buffer (`:CodeCompanionChat Toggle`) |
| `<leader>aa` | n, v | Actions palette (`:CodeCompanionActions`) |
| `<leader>ai` | n, v | Inline prompt (`:CodeCompanion`) |
| `<leader>ao` | n, v | OpenCode chat (ACP, writes code) |
| `<leader>ga` | v | Add visual selection to chat (`:CodeCompanionChat Add`) |

`<leader>a` alone stays a rust-buffer code-action map; `<leader>g*` holds the snacks
GitHub pickers — no conflicts.

## Troubleshooting

- **No response / connection errors** — `systemctl --user status gemini-web-proxy`;
  `journalctl --user -u gemini-web-proxy -n 50`.
- **Auth errors / ServiceLogin bounce** — Floorp session expired: log into
  gemini.google.com in Floorp, then `systemctl --user restart gemini-web-proxy`.
- **Wrong model** — check the chat header or the debug window (`gd` in chat buffer).
- **Health check** — `nvim --headless "+lua require('codecompanion')"
  "+checkhealth codecompanion" +qa` (load first: the plugin is lazy).
