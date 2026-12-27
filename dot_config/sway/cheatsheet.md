# Sway keybind cheatsheet

`$mod` = **Super** (`Mod4`). Direction keys are `h` `j` `k` `l` (vim-style).
The live source of truth is `~/.config/sway/config`.

## Applications & windows

| Key | Action |
|---|---|
| `Super+Return` | Terminal (`ghostty`) |
| `Super+d` | Launcher (`fuzzel`) |
| `Super+Shift+d` | Launcher fallback (`wofi`) |
| `Super+w` | Browser (`floorp`) |
| `Super+c` | CopyQ |
| `Super+q` | Kill focused window |
| `Super+Shift+c` | Reload sway |
| `Super+Shift+e` | Exit sway (confirmation prompt) |
| `Super+Shift+x` | Lock screen (`swaylock`) |
| `Super+Shift+F12` | Keyboard cleaning (60 s) |
| `Super+Ctrl+F12` | Keyboard + pointer cleaning (90 s) |

## Dictation (Hex)

Hex must be running. All processing stays local.

| Key | Action |
|---|---|
| `Super+space` | Start/stop dictation (`hex dictation toggle`) |
| `Super+Escape` | Cancel active dictation (`hex dictation cancel`) |
| `Super+Shift+v` | Paste last dictation (`hex paste-last`) |

## Focus & movement

| Key | Action |
|---|---|
| `Super+h/j/k/l` | Focus left/down/up/right |
| `Super+Shift+h/j/k/l` | Move container left/down/up/right |

## Layout

| Key | Action |
|---|---|
| `Super+b` | Split horizontal |
| `Super+v` | Split vertical |
| `Super+f` | Toggle fullscreen |
| `Super+Ctrl+f` | Toggle focus between tiling and floating |

## Resize mode (`Super+r`)

Enter with `Super+r`; the mode stays active for repeated adjustments.

| Key | Action |
|---|---|
| `h` / `l` | Shrink / grow container width |
| `k` / `j` | Shrink / grow container height |
| `Return` / `Escape` | Leave resize mode |

## Workspaces (AZERTY)

Workspace numbers are on the AZERTY top row; the key symbol is shown because
the binding uses the unshifted keysym. `workspace_auto_back_and_forth` is on.

| Switch | Move container | Workspace |
|---|---|---|
| `Super+ampersand` (`&`, key 1) | `Super+Shift+ampersand` | 1 |
| `Super+eacute` (`é`, key 2) | `Super+Shift+eacute` | 2 |
| `Super+quotedbl` (`"`, key 3) | `Super+Shift+quotedbl` | 3 |
| `Super+apostrophe` (`'`, key 4) | `Super+Shift+apostrophe` | 4 |
| `Super+parenleft` (`(`, key 5) | `Super+Shift+parenleft` | 5 |
| `Super+minus` (`-`, key 6) | `Super+Shift+minus` | 6 |
| `Super+egrave` (`è`, key 7) | `Super+Shift+egrave` | 7 |
| `Super+underscore` (`_`, key 8) | `Super+Shift+underscore` | 8 |
| `Super+ccedilla` (`ç`, key 9) | `Super+Shift+ccedilla` | 9 |
| `Super+agrave` (`à`, key 0) | `Super+Shift+agrave` | 10 |

Workspaces 1–5 map to the laptop output; 6–10 to the HDMI output.

## Screenshots (`grim` + `slurp`)

| Key | Action |
|---|---|
| `Super+Print` | Full screenshot → `~/Screenshots/` |
| `Super+Shift+Print` | Region screenshot → `~/Screenshots/` |
| `Super+Ctrl+Print` | Full screenshot → clipboard |
| `Super+Ctrl+Shift+Print` | Region screenshot → clipboard |

## Notifications

| Key | Action |
|---|---|
| `Ctrl+Space` | Dismiss current notification |
| `Ctrl+Shift+Space` | Dismiss all notifications |

## Media & brightness (hardware keys)

| Key | Action |
|---|---|
| `XF86AudioRaiseVolume` | Volume +5% (max 100%) |
| `XF86AudioLowerVolume` | Volume −5% |
| `XF86AudioMute` | Toggle mute |
| `XF86MonBrightnessUp` | Brightness +5% |
| `XF86MonBrightnessDown` | Brightness −5% |

## Mouse

- `Super` + left drag: move floating window
- `Super` + right drag: resize floating window

## Notes

- `Super+Shift+d` uses the optional `wofi` fallback launcher; `kbd-clean` is the
  local helper at `~/.local/bin/kbd-clean` (60 s disables keyboard, 90 s with
  `--pointer` also disables pointer devices).
- Bare `Super_L`/`Super_R` are bound to `nop` so VMware (XWayland) never sees
  a stray Super press; `Super+<key>` bindings still work normally.
- Not bound: `$mod+s` (stacking), `$mod+t` (tabbed), `$mod+Shift+t` (toggle
  split), `$mod+Shift+f` (floating toggle), `$mod+p` (focus parent), scratchpad
  bindings — they are commented out in the config.
