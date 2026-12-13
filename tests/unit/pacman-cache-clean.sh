#!/bin/bash
# Unit tests for scripts/pacman-cache-clean.sh.
#
# The sweep is exercised against a throwaway cache directory through the
# PACMAN_CACHE_DIR / PACMAN_DB_LOCK seams, so the rules are proven without
# touching /var/cache/pacman/pkg or needing root.
T_NAME="pacman-cache-clean"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/scripts/pacman-cache-clean.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

CACHE="$WORK/cache"
LOCK="$WORK/db.lck"

run_clean() {
    PACMAN_CACHE_DIR="$CACHE" PACMAN_DB_LOCK="$LOCK" bash "$SCRIPT"
}

# Fixtures cover every branch of both delete rules plus the things that must
# survive: files (not directories), non-`download-*` dirs, and fresh dirs.
seed_cache() {
    rm -rf "$CACHE"
    mkdir -p "$CACHE"

    mkdir -p "$CACHE/download-empty-old"
    touch -d '2 hours ago' "$CACHE/download-empty-old"

    mkdir -p "$CACHE/download-empty-fresh"

    mkdir -p "$CACHE/download-full-old"
    echo partial >"$CACHE/download-full-old/pkg.part"
    touch -d '3 days ago' "$CACHE/download-full-old"

    mkdir -p "$CACHE/download-full-fresh"
    echo partial >"$CACHE/download-full-fresh/pkg.part"

    # Non-empty and past the one-hour rule but under a day: rule 2 must not
    # touch it (its partial file could still belong to a paused download).
    mkdir -p "$CACHE/download-full-2h"
    echo partial >"$CACHE/download-full-2h/pkg.part"
    touch -d '2 hours ago' "$CACHE/download-full-2h"

    # Not a download temp dir: pacman still needs these.
    mkdir -p "$CACHE/pkg-old"
    touch -d '3 days ago' "$CACHE/pkg-old"

    # Regular file named like a temp dir: never matched (-type d).
    echo keep >"$CACHE/download-file-old"
    touch -d '3 days ago' "$CACHE/download-file-old"
}

echo "  -- delete rules (no db.lck)"
seed_cache
rm -f "$LOCK"
run_clean
rc=$?
assert_eq "$rc" "0" "exits 0"
assert_missing "$CACHE/download-empty-old" "empty dir older than an hour is deleted"
assert_missing "$CACHE/download-full-old" "stale non-empty dir is deleted"
assert_exists "$CACHE/download-empty-fresh" "fresh empty dir is kept"
assert_exists "$CACHE/download-full-fresh" "fresh non-empty dir is kept"
assert_exists "$CACHE/download-full-2h" "non-empty dir under a day is kept"
assert_exists "$CACHE/pkg-old" "non-download dir is untouched"
assert_exists "$CACHE/download-file-old" "regular file is untouched"

echo "  -- db.lck guard"
seed_cache
: >"$LOCK"
run_clean
rc=$?
assert_eq "$rc" "0" "exits 0 while locked"
assert_exists "$CACHE/download-empty-old" "locked: stale empty dir survives"
assert_exists "$CACHE/download-full-old" "locked: stale non-empty dir survives"

echo "  -- unsafe cache dir guard"
seed_cache
for bad in "/" "relative/cache" "/var" "/tmp" "/usr" "/var/../tmp" "/var/./cache"; do
    rc=0
    PACMAN_CACHE_DIR="$bad" PACMAN_DB_LOCK="$WORK/no-lock" bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "1" "refuses PACMAN_CACHE_DIR='$bad'"
done
assert_exists "$CACHE/download-full-old" "guard: nothing deleted"

echo "  -- missing cache dir is a no-op"
rc=0
PACMAN_CACHE_DIR="$WORK/does-not-exist" PACMAN_DB_LOCK="$LOCK" bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
assert_eq "$rc" "0" "missing cache dir exits 0"

echo "  -- symlinked override is resolved first"
for target in / /etc; do
    ln -sfn "$target" "$WORK/link"
    rc=0
    PACMAN_CACHE_DIR="$WORK/link" PACMAN_DB_LOCK="$LOCK" bash "$SCRIPT" >/dev/null 2>&1 || rc=$?
    assert_eq "$rc" "1" "symlink to $target is refused"
done
rm -f "$WORK/link"

echo "  -- idempotence"
rm -f "$LOCK"
run_clean
rc=$?
assert_eq "$rc" "0" "second run exits 0"
assert_missing "$CACHE/download-full-old" "second run leaves nothing stale"

finish
