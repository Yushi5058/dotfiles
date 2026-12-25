#!/bin/bash
# Full system upgrade: official repos as root, AUR packages as the login user.
# Installed to /usr/local/bin/weekly-upgrade by chezmoi and run by
# weekly-upgrade.timer (Friday 22:00, no catch-up — missed runs are reported
# by the user-level upgrade-remind.timer).
set -uo pipefail

AUR_USER="${AUR_USER:?AUR_USER not set (see weekly-upgrade.service drop-in)}"
PARU_BIN="${PARU_BIN:-/usr/sbin/paru}"
AUR_SUDO="${AUR_SUDO:-/usr/local/bin/pacman-aur-install}"
DB_LOCK="${PACMAN_DB_LOCK:-/var/lib/pacman/db.lck}"

log() { printf 'weekly-upgrade: %s\n' "$*"; }
rc=0

# pacman aborts on a held db lock; wait for a manual paru/pacman run to finish.
# A killed upgrade (e.g. forced shutdown mid-hook) leaves a stale lock: once no
# pacman process exists and the lock is older than a minute, remove it so the
# next run does not sit 15 minutes and fail. (Age guard avoids racing a pacman
# that has created the lock but whose process has not shown up in pgrep yet.)
wait_for_pacman() {
    local waited=0 age
    while [[ -e "$DB_LOCK" ]]; do
        if ! pgrep -x pacman >/dev/null 2>&1; then
            age=$(( $(date +%s) - $(stat -c %Y "$DB_LOCK" 2>/dev/null || echo 0) ))
            if (( age > 60 )); then
                log "removing stale pacman lock (age ${age}s, no pacman process)"
                rm -f -- "$DB_LOCK"
                break
            fi
        fi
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

# network-online.target can be satisfied before DNS actually resolves (seen
# 2026-12-04: every mirror failed with "Could not resolve host"), so probe DNS
# directly and give it time to come up before touching the mirrors. Several
# hosts are tried — any one resolving means the resolver works — so a single
# dead name cannot abort an otherwise fine run.
wait_for_network() {
    local waited=0 host
    while true; do
        for host in archlinux.org aur.archlinux.org geo.mirror.pkgbuild.com; do
            if getent hosts "$host" >/dev/null 2>&1; then
                return 0
            fi
        done
        if (( waited == 0 )); then
            log "waiting for DNS resolution..."
        fi
        if (( waited >= 300 )); then
            log "DNS still not resolving after 5 minutes"
            return 1
        fi
        sleep 10
        waited=$(( waited + 10 ))
    done
}

if ! wait_for_network; then
    log "no network — aborting, nothing was upgraded"
    exit 1
fi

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
    # Exact wording: upgrade-remind treats this line as the success marker —
    # rewording it here means rewording it there.
    log "all upgrades complete"
else
    log "finished with errors"
fi
exit "$rc"
