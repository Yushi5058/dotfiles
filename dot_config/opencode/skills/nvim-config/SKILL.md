---
name: nvim-config
description: Change Neovim configuration (lazy.nvim specs, LSP servers, plugin options) and prove the change works — syntax/stylua checks, headless verification that the client actually attaches, and the disk side effects of system packages/arborist. Use when adding or removing a plugin, swapping a language server, or editing lua under dot_config/nvim.
---

# Neovim config changes

## Layout

- `init.lua` → `core.lazy` (lazy.nvim bootstrap + spec import), then
  `core.options`, `core.autocmds`.
- One file per plugin in `lua/core/plugins/*.lua`, returning a lazy spec.
- `ftplugin/`, `ftdetect/`, `after/` for filetype-specific behaviour.
- External tools are mapped to system packages in `lua/core/system_tools.lua`
  (`M.tools`, pacman/paru/npm). `lua/core/plugins/lsp.lua` calls
  `require("core.system_tools").ensure({...})`, then `vim.lsp.config(...)` per
  server and a final `vim.lsp.enable({...})`. **All three must agree** — a
  tool left in the ensure list but not enabled still installs (and eats
  space). Missing tools auto-install via a floating terminal when needed;
  `:SystemToolsCheck` and `:SystemToolsSync` inspect/install manually. There is
  no Mason directory.
- Config lives in the chezmoi repo (`dot_config/nvim/…`); edit there and
  apply. `lazy-lock.json` / state files are not tracked.

## Checks before claiming success

```bash
luac5.1 -p dot_config/nvim/lua/core/plugins/<file>.lua     # parses
# (no luac5.1 on a fresh machine? the suite falls back to luac5.4/luac)
stylua --check dot_config/nvim/lua/core/plugins/<file>.lua # style (tabs, 4)
chezmoi apply ~/.config/nvim && chezmoi status | grep nvim  # nothing = in sync
```

Behavioural proof, headless, on a real project file:

```bash
nvim --headless <file> +'lua
  vim.wait(90000, function() return #vim.lsp.get_clients() > 0 end, 500)
  local names = {}
  for _, c in ipairs(vim.lsp.get_clients()) do names[c.name] = c end
  io.write("clients: " .. vim.inspect(vim.tbl_keys(names)) .. "\n")
' +qa
```

Assert the *set* of clients, not just that one attached — duplicates are the
usual bug. For a language server also check capabilities
(`completionProvider`, `hoverProvider`, `codeActionProvider`) and one real
round-trip (`textDocument/hover`), because "attached" does not mean "works".

## Traps hit in this config

- **Two servers for one filetype.** `easy-dotnet` ships a builtin Roslyn LSP
  (`easy_dotnet_in_process`, preloaded); `roslyn.nvim` registers another. Keep
  exactly one and disable the other in its own `setup`.
- **`plugin/`-directory scripts run at load.** If a plugin calls
  `vim.lsp.enable(...)` from `plugin/*.lua`, lazy-loading it on `ft` misses
  the buffer that triggered the load. Load such plugins eagerly.
- **System package remove ≠ config removal.** Remove the tool from
  `lua/core/system_tools.lua` and the `ensure` list first, otherwise Neovim
  auto-installs it again. AUR packages belong in `dot_config/packages/aur.txt`;
  repo packages in `base.txt`. `twiggy-language-server` is installed globally
  via npm because it has no pacman/AUR package.
- **arborist.nvim owns tree-sitter parsers** (`~/.local/share/nvim/site/parser`)
  and keeps git clones in `~/.cache/nvim/arborist/repos` (hundreds of MB).
  Deleting the parsers makes it re-download; never call them "stale" without
  checking which plugin installs them.
- **Disk**: `~/.local/share/nvim/lazy` and `arborist` clones dominate now;
  `blink.cmp/target` is a cargo build cache (safe to delete, the compiled lib
  lives in `lib/`).

## Approval points

Ask before: uninstalling system packages, removing plugins, changing which
language server owns a filetype, or deleting anything under
`~/.local/share/nvim` / `~/.cache/nvim`.

## Evidence to report

`luac5.1 -p` + `stylua --check` results, the headless client list with the actual
capabilities, and a `du -sh` figure if the change adds or removes packages.
