# CodeCompanion — Gemini web proxy

AI chat/inline in Neovim via [codecompanion.nvim](https://github.com/olimorris/codecompanion.nvim),
talking to the local OpenAI-compatible Gemini web proxy at `http://localhost:8100/v1`.

Spec lives in `dot_config/nvim/lua/core/plugins/codecompanion.lua` (lazy.nvim, pinned `^19.0.0`).

## Requirements

- Proxy running locally: `curl localhost:8100/v1/models` should respond.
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
            default = "gemini-web/gemini-3-pro",
            choices = { "gemini-web/gemini-3-pro" },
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

## Swapping models

List available slugs from the proxy:

```bash
curl -s localhost:8100/v1/models | jq -r '.data[].id'
```

Then either edit `schema.model.default` (and `choices`) in the plugin file, or per-request:

```
:CodeCompanionChat adapter=gemini_web model=gemini-web/gemini-neon
```

`choices` pins the model list so the adapter never calls `models_endpoint` on open —
drop it if you want the picker to enumerate everything the proxy serves.

## Keymaps

| Keys | Mode | Action |
|---|---|---|
| `<leader>ac` | n, v | Toggle chat buffer (`:CodeCompanionChat Toggle`) |
| `<leader>aa` | n, v | Actions palette (`:CodeCompanionActions`) |
| `<leader>ai` | n, v | Inline prompt (`:CodeCompanion`) |
| `<leader>ga` | v | Add visual selection to chat (`:CodeCompanionChat Add`) |

`<leader>a` alone stays a rust-buffer code-action map; `<leader>g*` holds the snacks
GitHub pickers — no conflicts.

## Troubleshooting

- **No response / connection errors** — proxy not running; start it first.
- **Wrong model** — check `:CodeCompanion` chat header or the debug window (`gd` in chat buffer).
- **Health check** — `:checkhealth codecompanion`.
