# 05-tools.zsh — Tool integrations (keychain, fzf, zoxide, atuin)

# Keychain must initialize before atuin: atuin's init starts a background
# subshell that leaves keychain unable to read /dev/tty, so pressing Enter at
# its unlock prompt fails with "Error: [Errno 5] Input/output error" and the
# SSH key is never added.
if command -v keychain >/dev/null 2>&1 && [[ -r ~/.ssh/id_ed25519 ]]; then
  eval "$(keychain add --eval ~/.ssh/id_ed25519)"
fi

# Shell integrations
[[ -t 1 ]] && eval "$(fzf --zsh)"
eval "$(zoxide init --cmd cd zsh)"

# Atuin
[ -f "$HOME/.atuin/bin/env" ] && . "$HOME/.atuin/bin/env"
eval "$(atuin init zsh)"

# GPG
export GPG_TTY=$(tty)

# Local bin env
[ -f "$HOME/.local/bin/env" ] && . "$HOME/.local/bin/env"

# Bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"
[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"
