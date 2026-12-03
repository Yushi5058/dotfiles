#!/bin/bash
# Full system upgrade: official repos as root, AUR packages as the login user.
# Installed to /usr/local/bin/weekly-upgrade by chezmoi and run by
# weekly-upgrade.timer (Friday 03:00, catch-up after resume).
set -uo pipefail

AUR_USER="${AUR_USER:?AUR_USER not set (see weekly-upgrade.service drop-in)}"
PARU_BIN="${PARU_BIN:-/usr/sbin/paru}"
AUR_SUDO="${AUR_SUDO:-/usr/local/bin/pacman-aur-install}"

log() { printf 'weekly-upgrade: %s\n' "$*"; }
rc=0

# pacman aborts on a held db lock; wait for a manual paru/pacman run to finish.
wait_for_pacman() {
    local waited=0
    while [[ -e /var/lib/pacman/db.lck ]]; do
        if (( waited == 0 )); then
            log "pacman database is locked, waiting..."
        fi
        if (( waited >= 900 )); then
            log "pacman lock still held after 15 minutes, giving up"
            return 1
        fi
        sleep 10
        waited=$(( waited + 10 ))
    done
}

log "repository upgrade (pacman -Syu)"
if wait_for_pacman && pacman -Syu --noconfirm --noprogressbar; then
    log "repository upgrade ok"
else
    log "repository upgrade FAILED — continuing with AUR"
    rc=1
fi

# makepkg refuses to build as root, so the AUR half runs as the login user.
# paru's escalation command is replaced by a root helper that only accepts
# `pacman -U` on locally built package archives (see pacman-aur-install).
AUR_HOME="$(getent passwd "$AUR_USER" | cut -d: -f6)"
if [[ -z "$AUR_HOME" ]]; then
    log "user '$AUR_USER' not found — skipping AUR"
    exit 1
fi

log "AUR upgrade (paru -Sua as $AUR_USER)"
if runuser -u "$AUR_USER" -- env \
        HOME="$AUR_HOME" \
        USER="$AUR_USER" \
        LOGNAME="$AUR_USER" \
        PATH="$AUR_HOME/.local/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
        "$PARU_BIN" -Sua --noconfirm --skipreview --removemake --sudo "$AUR_SUDO"; then
    log "AUR upgrade ok"
else
    log "AUR upgrade FAILED"
    rc=1
fi

if (( rc == 0 )); then
    log "all upgrades complete"
else
    log "finished with errors"
fi
exit "$rc"
