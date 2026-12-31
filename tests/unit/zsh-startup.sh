#!/bin/bash
# Guards zsh startup invariants documented in conf.d/05-tools.zsh and dot_zshrc:
# keychain ordering (atuin's background subshell breaks its /dev/tty prompt)
# and auto-tmux guards.
T_NAME="zsh-startup"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TOOLS="$REPO_ROOT/dot_config/zsh/conf.d/05-tools.zsh"
ZSHRC="$REPO_ROOT/dot_config/zsh/dot_zshrc"

assert_exists "$TOOLS" "tools config exists"
assert_exists "$ZSHRC" "zshrc exists"

keychain_line=$(grep -n 'keychain add --eval' "$TOOLS" | head -1 | cut -d: -f1)
atuin_line=$(grep -n 'atuin init zsh' "$TOOLS" | head -1 | cut -d: -f1)
if [[ -n "$keychain_line" && -n "$atuin_line" && "$keychain_line" -lt "$atuin_line" ]]; then
    ok "keychain initializes before atuin background subshell"
else
    bad "keychain must initialize before atuin init"
fi

if grep -qF 'command -v keychain' "$TOOLS" &&
    grep -qF 'keychain add --eval' "$TOOLS" &&
    grep -qF '.ssh/id_ed25519' "$TOOLS"; then
    ok "keychain guarded and loads the default ed25519 key"
else
    bad "keychain guard/key path missing"
fi

if grep -qF 'tmux new-session -A -s main && exit' "$ZSHRC"; then
    ok "zshrc auto-attaches/creates tmux session main with fallback"
else
    bad "tmux auto-start missing from zshrc"
fi

if grep -qF -- '-o interactive' "$ZSHRC" &&
    grep -qF -- '-z ${TMUX:-}' "$ZSHRC" &&
    grep -qF -- '-z ${ZSH_EXECUTION_STRING:-}' "$ZSHRC" &&
    grep -qF -- '-t 0 && -t 1' "$ZSHRC"; then
    ok "tmux auto-start skips nested/non-interactive/non-tty shells"
else
    bad "tmux auto-start guard incomplete (TMUX/interactive/tty/ZSH_EXECUTION_STRING)"
fi

if grep -qF 'command -v tmux' "$ZSHRC"; then
    ok "tmux availability checked before starting"
else
    bad "tmux command check missing"
fi

tmux_line=$(grep -n 'tmux new-session -A -s main' "$ZSHRC" | head -1 | cut -d: -f1)
confd_line=$(grep -nF 'for f in "$ZDOTDIR"/conf.d' "$ZSHRC" | head -1 | cut -d: -f1)
if [[ -n "$tmux_line" && -n "$confd_line" && "$tmux_line" -lt "$confd_line" ]]; then
    ok "tmux startup runs before conf.d work"
else
    bad "tmux startup must precede conf.d loop"
fi

if command -v zsh >/dev/null 2>&1; then
    if zsh -n "$TOOLS" "$ZSHRC" 2>/dev/null; then
        ok "zsh configs parse"
    else
        bad "zsh config syntax error"
    fi
else
    ok "zsh not installed; syntax check skipped"
fi

# Runtime guard checks use stubbed tmux and a throwaway ZDOTDIR; skipped when
# zsh/script are unavailable (the CI image has neither).
if command -v zsh >/dev/null 2>&1 && command -v script >/dev/null 2>&1; then
    tmp=$(mktemp -d)
    mkdir -p "$tmp/bin" "$tmp/zdot/conf.d" "$tmp/home"
    cp "$ZSHRC" "$tmp/zdot/.zshrc"
    printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$*" >> "$TMUX_STUB_LOG"' >"$tmp/bin/tmux"
    chmod +x "$tmp/bin/tmux"
    : >"$tmp/calls"

    # Interactive TTY shell with no TMUX must ask tmux for main session.
    script -qec "env -u TMUX ZDOTDIR='$tmp/zdot' HOME='$tmp/home' PATH='$tmp/bin:$PATH' TMUX_STUB_LOG='$tmp/calls' zsh -i" /dev/null >/dev/null 2>&1
    assert_eq "$(cat "$tmp/calls")" "new-session -A -s main" \
        "runtime: interactive tty shell starts tmux main"

    # Command runner (`zsh -ic`) must skip tmux even without TMUX set.
    : >"$tmp/calls"
    script -qec "env -u TMUX ZDOTDIR='$tmp/zdot' HOME='$tmp/home' PATH='$tmp/bin:$PATH' TMUX_STUB_LOG='$tmp/calls' zsh -ic 'echo ok'" /dev/null >/dev/null 2>&1
    assert_eq "$(cat "$tmp/calls")" "" "runtime: zsh -ic skips tmux"

    # Shell already inside tmux must skip auto-attach.
    : >"$tmp/calls"
    script -qec "TMUX=1 ZDOTDIR='$tmp/zdot' HOME='$tmp/home' PATH='$tmp/bin:$PATH' TMUX_STUB_LOG='$tmp/calls' zsh -i" /dev/null >/dev/null 2>&1
    assert_eq "$(cat "$tmp/calls")" "" "runtime: shell inside tmux skips auto-attach"

    rm -rf "$tmp"
else
    ok "zsh/script missing; runtime auto-tmux checks skipped"
fi

finish
