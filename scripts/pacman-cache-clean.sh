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

if [[ -e /var/lib/pacman/db.lck ]]; then
    exit 0
fi

find /var/cache/pacman/pkg -mindepth 1 -maxdepth 1 -type d -name 'download-*' -empty -mmin +60 -delete || true
find /var/cache/pacman/pkg -mindepth 1 -maxdepth 1 -type d -name 'download-*' -mtime +0 -exec rm -rf -- {} +
