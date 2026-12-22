#!/bin/bash
# Guards the leader-only Sway keymap: outside mode blocks only $mod+space may
# bind an action; everything else must live in a mode (and be reachable via
# which-key).
# shellcheck disable=SC2034 # read by assert.sh's finish()
T_NAME="sway-keybinds"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CFG="$REPO_ROOT/dot_config/sway/config.tmpl"

assert_exists "$CFG" "sway config template exists"

root_actions="$(awk '
    {
        depth = depth + gsub(/\{/, "{") - gsub(/\}/, "}")
        line = $0
        is_bind = line ~ /^[[:space:]]*bindsym[[:space:]]/
        if (depth == 0 && is_bind) {
            if (line ~ /\$mod\+space/) next
            if (line ~ /Super_[LR]/) next
            print line
        }
    }
' "$CFG")"

if [[ -z "$root_actions" ]]; then
    ok "no legacy root bindings outside modes"
else
    bad "legacy root bindings found: $(printf '%s' "$root_actions" | head -3)"
fi

if grep -qE '^[[:space:]]*bindsym[[:space:]]+\$mod\+space[[:space:]]+mode "leader"' "$CFG"; then
    ok "leader is reachable via \$mod+space"
else
    bad "leader is reachable via \$mod+space"
fi

if grep -qE '^[[:space:]]*mode "leader"[[:space:]]*\{' "$CFG"; then
    ok "leader mode block present"
else
    bad "leader mode block present"
fi

leader_body="$(awk '
    /^[[:space:]]*mode "leader"/ { inleader = 1; next }
    inleader && /^}/ { inleader = 0; next }
    inleader { print }
' "$CFG")"
if grep -qE '^[[:space:]]*bindsym.*exec \$wk run' <<<"$leader_body"; then
    ok "leader leaves route through which-key run"
else
    bad "leader leaves route through which-key run"
fi

finish
