#!/bin/bash
# Guards tmux workflow config invariants: terminal settings, plugin list/order,
# inline keybind comments, TPM at the bottom, Atuin tmux popup enabled.
T_NAME="tmux-config"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONF="$REPO_ROOT/dot_config/tmux/tmux.conf"
ATUIN="$REPO_ROOT/dot_config/private_atuin/private_config.toml"
ZSHRC="$REPO_ROOT/dot_config/zsh/dot_zshrc"

assert_exists "$CONF" "tmux config exists"
assert_exists "$ATUIN" "atuin config exists"
assert_exists "$ZSHRC" "zshrc exists"

if [[ "$(grep -cE '^[[:space:]]*set(-option)?[[:space:]]+-g[[:space:]]+default-terminal' "$CONF")" == 1 ]] &&
    grep -qE '^[[:space:]]*set(-option)?[[:space:]]+-g[[:space:]]+default-terminal[[:space:]]+"tmux-256color"' "$CONF"; then
    ok "default-terminal set once to tmux-256color"
else
    bad "default-terminal should be set once to tmux-256color"
fi

if ! grep -q 'default-terminal "\${TERM}"' "$CONF"; then
    ok "no stale \${TERM} default-terminal line"
else
    bad "stale default-terminal \"\${TERM}\" still present"
fi

if grep -qE '^[[:space:]]*set(-option)?[[:space:]]+-g[[:space:]]+default-shell[[:space:]]+/usr/bin/zsh' "$CONF"; then
    ok "default-shell set to /usr/bin/zsh"
else
    bad "default-shell missing"
fi

for plugin in tmux-plugins/tpm tmux-plugins/tmux-resurrect tmux-plugins/tmux-continuum \
    tmux-plugins/tmux-yank sainnhe/tmux-fzf fcsonline/tmux-thumbs tmux-plugins/tmux-prefix-highlight; do
    if grep -qF "set -g @plugin '$plugin'" "$CONF"; then
        ok "plugin: $plugin"
    else
        bad "missing plugin: $plugin"
    fi
done

if ! grep -q 'nordtheme/tmux' "$CONF"; then
    ok "nordtheme plugin removed"
else
    bad "nordtheme plugin still present"
fi

if awk '/^[[:space:]]*set -g @plugin / { if ($0 !~ /#[[:space:]]*[^[:space:]]/) exit 1 }' "$CONF"; then
    ok "every plugin line has an inline keybind/behaviour comment"
else
    bad "plugin line missing inline comment"
fi

last_line=$(awk 'NF { line = $0 } END { print line }' "$CONF")
assert_eq "$last_line" "run '~/.config/tmux/plugins/tpm/tpm'" "TPM run is last non-empty line"

active_count=$(grep -E '^[[:space:]]*set' "$CONF" | grep -c '@resurrect-capture-pane-contents')
if [[ "$active_count" == 1 ]] && grep -qF "set -g @resurrect-capture-pane-contents 'off'" "$CONF"; then
    ok "resurrect pane contents disabled once"
else
    bad "duplicate/missing @resurrect-capture-pane-contents off"
fi

if grep -qF 'set -g allow-passthrough off' "$CONF"; then
    ok "OSC52 passthrough remains disabled"
else
    bad "allow-passthrough off missing"
fi

if awk '
    /^\[/ { in_tmux = ($0 == "[tmux]"); next }
    in_tmux && /^[[:space:]]*enabled[[:space:]]*=[[:space:]]*true([[:space:]]*#.*)?$/ { found = 1 }
    END { exit !found }
' "$ATUIN"; then
    ok "atuin tmux popup enabled"
else
    bad "atuin [tmux] enabled = true missing"
fi

if grep -qF 'tmux new -s <project>' "$ZSHRC"; then
    ok "per-project tmux session command documented"
else
    bad "per-project tmux session comment missing"
fi

# Parse the config in an isolated server when tmux is available. Drop the TPM
# run line so the check works in a bare checkout without plugins installed.
if command -v tmux >/dev/null 2>&1; then
    tmp_conf=$(mktemp)
    trap 'rm -f "${tmp_conf:-}"' EXIT
    grep -vF "run '~/.config/tmux/plugins/tpm/tpm'" "$CONF" >"$tmp_conf"
    sock="tmux-config-test-$$-$RANDOM"
    if out=$(timeout 10 tmux -L "$sock" -f "$tmp_conf" new-session -d -s config-test 2>&1); then
        ok "tmux parses tmux.conf in isolated server"
        got=$(tmux -L "$sock" display-message -p '#{default-terminal}|#{default-shell}' 2>/dev/null || true)
        assert_eq "$got" "tmux-256color|/usr/bin/zsh" "tmux applies terminal/shell options"
        got=$(tmux -L "$sock" show-options -gv prefix 2>/dev/null || true)
        assert_eq "$got" "C-x" "tmux applies prefix C-x"
    else
        bad "tmux config parse failed: $out"
    fi
    tmux -L "$sock" kill-server 2>/dev/null || true
    rm -f "$tmp_conf"
else
    ok "tmux not installed - config parse check skipped"
fi

finish
