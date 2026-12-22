#!/bin/bash
# Guards the Sway keymap invariants:
# - legacy $mod+... binds are restored and every root binding is preceded by a
#   standalone `# wk:` comment (Sway treats inline comments as arguments — that
#   bug once created duplicate workspaces)
# - pressing Super shows that overlay; releasing it hides unless a mode is active
# - every mode resets to default on Super so old binds work from any submode
# - leader remains reachable via $mod+space and its leaves route through which-key
# shellcheck disable=SC2034 # read by assert.sh's finish()
T_NAME="sway-keybinds"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CFG="$REPO_ROOT/dot_config/sway/config.tmpl"

assert_exists "$CFG" "sway config template exists"

if grep -qE '^[[:space:]]*bindsym.*#[[:space:]]*wk:' "$CFG"; then
    bad "inline # wk: annotation on a bindsym line (Sway keeps it as command args)"
else
    ok "no inline # wk: annotations on bindsym lines"
fi

root_binds="$(awk '
    {
        depth = depth + gsub(/\{/, "{") - gsub(/\}/, "}")
        line = $0
        is_bind = line ~ /^[[:space:]]*bindsym[[:space:]]/
        if (depth == 0 && is_bind && line !~ /Super_[LR]/) print line
    }
' "$CFG")"

if grep -qE '^[[:space:]]*bindsym' <<<"$root_binds"; then
    ok "legacy root bindings restored ($(wc -l <<<"$root_binds") binds)"
else
    bad "no legacy root bindings found"
fi

unannotated="$(awk '
    {
        depth = depth + gsub(/\{/, "{") - gsub(/\}/, "}")
        line = $0
        is_bind = line ~ /^[[:space:]]*bindsym[[:space:]]/
        if (depth == 0 && is_bind && line !~ /Super_[LR]/ &&
            prev !~ /^[[:space:]]*#[[:space:]]*wk:/) print line
        prev = line
    }
' "$CFG")"
if [[ -z "$unannotated" ]]; then
    ok "every root binding is preceded by a # wk: label"
else
    bad "root bindings without a preceding # wk: label: $(head -3 <<<"$unannotated")"
fi

if grep -qE '^[[:space:]]*bindsym[[:space:]]+\$mod\+space[[:space:]]+mode "leader"' <<<"$root_binds"; then
    ok "leader is reachable via \$mod+space"
else
    bad "leader is reachable via \$mod+space"
fi

if grep -qE '^[[:space:]]*bindsym[[:space:]]+--no-repeat[[:space:]]+--no-warn[[:space:]]+Super_L[[:space:]]+exec[[:space:]]+\$wk[[:space:]]+show default' "$CFG" &&
    grep -qE '^[[:space:]]*bindsym[[:space:]]+--no-warn[[:space:]]+--release[[:space:]]+Super_L[[:space:]]+exec[[:space:]]+\$wk[[:space:]]+release' "$CFG"; then
    ok "hold-Super shows the default map and release hides it"
else
    bad "hold-Super show/release bindings"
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

mode_count="$(grep -cE '^[[:space:]]*mode "[^"]+"[[:space:]]*\{' "$CFG")"
reset_count="$(grep -cE '^[[:space:]]*bindsym[[:space:]]+--no-repeat[[:space:]]+--no-warn[[:space:]]+Super_L[[:space:]]+mode "default";[[:space:]]+exec[[:space:]]+\$wk[[:space:]]+show default' "$CFG")"
assert_eq "$reset_count" "$mode_count" "Super resets to default from every mode"


hidden_actions="$(awk '
    {
        depth = depth + gsub(/\{/, "{") - gsub(/\}/, "}")
        line = $0
        is_bind = line ~ /^[[:space:]]*bindsym[[:space:]]/
        if (depth == 0 && is_bind && line !~ /Super_[LR]/ &&
            line !~ /\$mod\+space[[:space:]]+mode/ && line !~ /\$mod\+r[[:space:]]+mode/ &&
            line !~ /exec \$wk hide;/) print line
    }
' "$CFG")"
if [[ -z "$hidden_actions" ]]; then
    ok "every root action hides the overlay on execution"
else
    bad "root actions missing hide prefix: $(head -3 <<<"$hidden_actions")"
fi

finish
