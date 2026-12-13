#!/bin/bash
# Cleanup of stale pacman download temp dirs, run daily by
# pacman-cache-clean.timer as root.
#
# pacman 7 unpacks downloads into $cachedir/download-XXXXXX as the alpm
# sandbox user; an interrupted download strands the directory and
# `pacman -Scc` cannot clear it — its cache sweep unlinks entries, and
# unlink(2) on a directory fails with EISDIR.
#
# Skip while a transaction is running (db.lck held). Then:
#   1. drop empty leftovers older than an hour (an active download always
#      holds at least one file, so an empty old dir is always abandoned);
#   2. drop any leftover at all once it is a day old.
# Both rules are mtime-guarded on purpose: a directory an active
# transaction could own is always fresh, so the db.lck check above is
# defence in depth — the check-then-act window cannot delete anything a
# running download needs. Rule 1 masks its errors (`|| true`): the benign
# ENOTEMPTY race (a file appearing between the -empty test and -delete)
# is retried by rule 2 next run. Rule 2 does not mask — root rm -rf
# failing on a local filesystem is a real anomaly and should fail the
# unit instead of hiding it.
set -euo pipefail
trap 'echo "pacman-cache-clean: failed at line $LINENO" >&2' ERR

# Overridable only so tests can point the sweep at a throwaway directory; the
# defaults are what the installed unit uses (no environment is set for it).
CACHE_DIR="${PACMAN_CACHE_DIR:-/var/cache/pacman/pkg}"
DB_LOCK="${PACMAN_DB_LOCK:-/var/lib/pacman/db.lck}"

# The delete rule below is `rm -rf --`, so the directory is resolved and checked
# before find runs. readlink -f defeats a symlinked override (a test seam that
# points at / would otherwise slip past the name check). Rejected: non-absolute
# paths (they would sweep the caller's cwd), `/`, and the top-level system
# directories even when they look plausible — the only sane target is a pacman
# cache dir. (An empty override is not reachable, `:-` falls back to the
# default above.)
case "$CACHE_DIR" in
    /*) ;;
    *)
        echo "pacman-cache-clean: refusing non-absolute cache dir '$CACHE_DIR'" >&2
        exit 1
        ;;
esac
# `.` and `..` segments would let the string checks below be bypassed
# ("/var/../tmp" is not literally "/tmp" but resolves to it).
case "/$CACHE_DIR/" in
    */./* | */../*)
        echo "pacman-cache-clean: refusing cache dir with dot segments '$CACHE_DIR'" >&2
        exit 1
        ;;
esac
if resolved="$(readlink -f -- "$CACHE_DIR" 2>/dev/null)" && [[ -n "$resolved" ]]; then
    CACHE_DIR="$resolved"
fi
case "$CACHE_DIR" in
    / | /bin | /boot | /dev | /etc | /home | /lib | /lib64 | /mnt | /opt | /proc | /root \
        | /run | /sbin | /srv | /sys | /tmp | /usr | /var)
        echo "pacman-cache-clean: refusing system directory '$CACHE_DIR'" >&2
        exit 1
        ;;
esac

if [[ -e "$DB_LOCK" ]]; then
    exit 0
fi

# Mirrors the unit's ConditionPathIsDirectory: nothing to sweep, nothing to do.
if [[ ! -d "$CACHE_DIR" ]]; then
    exit 0
fi

find "$CACHE_DIR" -xdev -mindepth 1 -maxdepth 1 -type d -name 'download-*' -empty -mmin +60 -delete || true
find "$CACHE_DIR" -xdev -mindepth 1 -maxdepth 1 -type d -name 'download-*' -mtime +0 -exec rm -rf -- {} +
