#!/bin/bash
# Guards the current Sway keymap invariants (pre-which-key setup):
# - no inline comments on bindsym lines (Sway keeps them as command arguments)
# - bare Super nop bindings are present (VMware XWayland workaround)
# - no which-key overlay hooks remain
# - resize mode + its original $mod+r binding are intact
# - cheatsheet.md exists
# shellcheck disable=SC2034 # read by assert.sh's finish()
T_NAME="sway-keybinds"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CFG="$REPO_ROOT/dot_config/sway/config.tmpl"
SHEET="$REPO_ROOT/dot_config/sway/cheatsheet.md"

assert_exists "$CFG" "sway config template exists"
assert_exists "$SHEET" "keybind cheatsheet exists"

if grep -qE '^[[:space:]]*bindsym[^#]*#' "$CFG"; then
    bad "inline comment on a bindsym line (Sway would keep it as arguments)"
else
    ok "no inline comments on bindsym lines"
fi

super_nops="$(grep -cE '^[[:space:]]*bindsym[[:space:]]+--no-warn[[:space:]]+--release[[:space:]]+Super_[LR][[:space:]]+nop$' "$CFG")"
assert_eq "$super_nops" "2" "bare Super_L/Super_R release nop binds present"

if grep -qE 'exec \$wk|\$wk show|\$wk hide|which-key' "$CFG"; then
    bad "which-key overlay hooks still present in sway config"
else
    ok "no which-key overlay hooks in sway config"
fi

if grep -qE '^[[:space:]]*mode "resize"[[:space:]]*\{' "$CFG" &&
    grep -qE '^[[:space:]]*bindsym[[:space:]]+\$mod\+r[[:space:]]+mode "resize"$' "$CFG" &&
    grep -qE '^[[:space:]]*bindsym[[:space:]]+\$left[[:space:]]+resize shrink width 10px$' "$CFG" &&
    grep -qE '^[[:space:]]*bindsym[[:space:]]+Escape[[:space:]]+mode "default"$' "$CFG"; then
    ok "resize mode and \$mod+r binding intact"
else
    bad "resize mode / \$mod+r binding missing or altered"
fi

if grep -q 'Super+Return' "$SHEET" && grep -q 'Super+Print' "$SHEET" && grep -q 'Super+r' "$SHEET"; then
    ok "cheatsheet covers basics, screenshots and resize"
else
    bad "cheatsheet missing key sections"
fi

if grep -qF 'bindsym $mod+space exec hex dictation toggle' "$CFG" &&
    grep -qF 'bindsym $mod+Escape exec hex dictation cancel' "$CFG" &&
    grep -qF 'bindsym $mod+Shift+v exec hex paste-last' "$CFG" &&
    grep -q 'Super+space' "$SHEET" && grep -q 'Super+Escape' "$SHEET" && grep -q 'Super+Shift+v' "$SHEET"; then
    ok "Hex dictation bindings and cheatsheet present"
else
    bad "Hex dictation bindings missing from config or cheatsheet"
fi

finish
