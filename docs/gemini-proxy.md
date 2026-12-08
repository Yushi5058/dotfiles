# Gemini Web Proxy — auto-auth from Floorp

Local OpenAI-compatible API for Gemini (`127.0.0.1:8100`) with **zero manual
cookie copying**: cookies are harvested from Floorp on every start and fed to
[FarisHijazi/gemini-web-api](https://github.com/FarisHijazi/gemini-web-api).
Powers Neovim's [codecompanion](codecompanion.md), any OpenAI SDK, or plain curl.

## Components

| Piece | Path | Role |
|---|---|---|
| Wrapper | `~/.local/bin/start-gemini-proxy` | Snapshot `cookies.sqlite`, extract auth, exec proxy |
| Launcher | `~/.local/share/gemini-proxy-launcher.py` | Stock server + Floorp jar + real model list |
| Service | `~/.config/systemd/user/gemini-web-proxy.service` | `Restart=on-failure`, `RestartSec=5`, enabled at login |
| Upstream | `uv run --with git+https://github.com/FarisHijazi/gemini-web-api` | The API server itself (pinned to git HEAD via uv cache) |

All managed by chezmoi — `chezmoi apply` deploys everything.

## How auth works

1. Wrapper finds the freshest `cookies.sqlite` under
   `~/.floorp` (also checks `~/.var/app/one.ablaze.floorp/.floorp`,
   `~/.config/floorp`).
2. Copies it **plus `-wal`/`-shm`** to a `mktemp -d` dir (mode 700) so Floorp's
   SQLite lock never interferes.
3. `python3` extracts:
   - `GEMINI_1PSID` / `GEMINI_1PSIDTS` — what the proxy reads natively
     (most recently accessed row wins; errors out if `__Secure-1PSID` missing);
   - `GEMINI_JAR_JSON` — the full auth jar: `.google.com` core cookies **plus
     `gemini.google.com`-specific ones** (`COMPASS`, `OSID`, `__Secure-OSID`).
     Core-only gets bounced to `ServiceLogin` — Google rejects two-cookie auth.
4. Temp dir is deleted **before** `exec` — no cookie file ever survives on disk;
   the jar lives only in the process environment.
5. `exec` runs the launcher (`uv run --with git+…`), which monkeypatches:
   - `config.get_full_jar()` → returns `GEMINI_JAR_JSON`
     (upstream only reads Chrome's store and returns `{}` when `GEMINI_1PSID`
     is set — the reason env-cookie deploys authenticate as UNAUTHENTICATED);
   - `config.list_public_models()` → the account's real model set.

Server binds `127.0.0.1:8100` (`GEMINI_API_HOST`/`GEMINI_API_PORT`).

## Models

| Slug | Notes |
|---|---|
| `gemini-neon` | Neon tier (Google AI Pro subscription) |
| `gemini-4-hydrogen` | |
| `gemini-carbon` | |
| `gemini-auto` | Google picks per prompt |

Verified live via `client.resolve_model()` against the account registry.
Upstream ships a static `gemini-3-*` list this account does **not** serve —
requests for unknown slugs silently fall back to Google's default. If the
subscription's model set changes, update the list in `gemini-proxy-launcher.py`.

## Operations

```bash
systemctl --user status  gemini-web-proxy   # check
systemctl --user restart gemini-web-proxy   # re-read Floorp cookies
systemctl --user stop    gemini-web-proxy   # stop
journalctl --user -u gemini-web-proxy -f    # logs
curl -s localhost:8100/v1/status            # {"status":"ok",...}
curl -s localhost:8100/v1/models            # live model IDs
```

Test a completion:

```bash
curl -s localhost:8100/v1/chat/completions -H 'Content-Type: application/json' \
  -d '{"model":"gemini-neon","messages":[{"role":"user","content":"Reply with OK"}]}'
```

Anything speaking the OpenAI API works:

```python
from openai import OpenAI
client = OpenAI(base_url="http://localhost:8100/v1", api_key="dummy-key")
print(client.chat.completions.create(
    model="gemini-neon",
    messages=[{"role": "user", "content": "hello"}],
).choices[0].message.content)
```

## Troubleshooting

| Symptom | Cause / fix |
|---|---|
| Service flapping, log shows `__Secure-1PSID missing` | Not logged into gemini.google.com in Floorp → log in, `systemctl --user restart gemini-web-proxy` |
| `Permission denied or unauthenticated` in logs | Session expired or jar incomplete → same fix |
| Requests hang at startup | First `uv run` syncing deps; subsequent starts are instant |
| `no such table: moz_cookies` | Floorp schema/version mismatch — check `sqlite3 cookies.sqlite '.schema moz_cookies'` |
| Port already in use | Stale manual process: `pkill -f gemini-proxy-launcher` (bracket the last letter to avoid matching your own shell), then restart the service |
| Canned refusals ("I'm having a hard time fulfilling…") | Two clients on one web session (browser tab + proxy) or account flagged → keep codecompanion idle while the web chat is used (see `docs/codecompanion.md` *Gemini idle*), or stop the proxy entirely and let the account cool down |

Security notes: no cookies are written to disk (jar is env-only); the proxy has
`api_key_required=false` but binds loopback only — do not expose `8100`.
