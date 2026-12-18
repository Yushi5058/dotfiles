# 02-path.zsh — PATH exports

export PATH="$HOME/.local/bin:$HOME/.symfony5/bin:$HOME/.cargo/bin:$PATH"
export PATH="$HOME/.opencode/bin:$PATH"

# rg config path
export RIPGREP_CONFIG_PATH="$HOME/.config/.ripgreprc"

# dotnet tools
export PATH="$PATH:$HOME/.dotnet/tools"

# .NET 10 SDK + runtime installed user-locally (dotnet-install.sh --channel 10.0).
# Prefer it over /usr/share/dotnet, where the ASP.NET Core 10 runtime may be missing
# (net10.0 builds then fail with NETSDK1226). Guarded: no-op when absent.
if [[ -x "$HOME/.dotnet/dotnet" ]]; then
  export DOTNET_ROOT="$HOME/.dotnet"
  export PATH="$HOME/.dotnet:$PATH"
fi

# Default editor
export EDITOR="nvim"

# Android SDK 
export ANDROID_HOME=$HOME/Android/Sdk
export ANDROID_SDK_ROOT=$ANDROID_HOME
export PATH=$PATH:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator

# pnpm — global shims (pnpm, pnx, pn) live in $PNPM_HOME/bin
export PNPM_HOME="$HOME/.local/share/pnpm"
typeset -U path
path=("$PNPM_HOME/bin" $path)
export PATH
