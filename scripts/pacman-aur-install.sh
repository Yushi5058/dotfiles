#!/bin/bash
# Root helper used as paru's escalation command (--sudo).
#
# paru builds pacman as:  pacman --<op> [--flags] -- [targets...]
# so this helper receives e.g.
#
#   pacman-aur-install /usr/sbin/pacman --upgrade --noconfirm -- /path/pkg.tar.zst
#
# It only allows the operations paru needs during an AUR upgrade, and for
# --upgrade every target must be a locally built package archive.
# Sudoers rule (installed by chezmoi):
#   <user> ALL=(root) NOPASSWD: /usr/local/bin/pacman-aur-install
set -euo pipefail

SELF=/usr/local/bin/pacman-aur-install
PACMAN=/usr/sbin/pacman

die() { echo "pacman-aur-install: $*" >&2; exit 1; }

# paru runs this unprivileged; re-exec through sudo -n (allowed by the rule).
if [[ $EUID -ne 0 ]]; then
    exec sudo -n -- "$SELF" "$@"
fi

# paru's sudo keepalive probe passes no arguments; newer paru passes -v
# (mirroring `sudo -v`/`--validate`) — seen live: paru aborted the weekly
# AUR step with "refusing command '-v'". Nothing to validate under a
# NOPASSWD rule, so acknowledge and exit, but only as the sole argument so
# a hypothetical combined invocation still fails visibly instead of
# silently skipping the real pacman work.
if [[ $# -eq 0 ]]; then
    exit 0
fi
if [[ $# -eq 1 && ( $1 == -v || $1 == --validate ) ]]; then
    exit 0
fi

[[ "$(basename -- "$1")" == pacman ]] || die "refusing command '$1'"
shift

is_pkg_file() {
    [[ -f "$1" ]] || return 1
    case "$1" in
        *.pkg.tar|*.pkg.tar.zst|*.pkg.tar.xz|*.pkg.tar.gz|*.pkg.tar.bz2|*.pkg.tar.lz4|*.pkg.tar.lzo|*.pkg.tar.lrz|*.pkg.tar.Z)
            return 0
            ;;
    esac
    return 1
}

op=""
seen_sep=0
args=()

for arg in "$@"; do
    if (( seen_sep )); then
        if [[ $op == --upgrade || $op == -U ]]; then
            is_pkg_file "$arg" || die "refusing non-package target '$arg'"
        fi
        args+=("$arg")
        continue
    fi

    case "$arg" in
        --)
            seen_sep=1
            args+=("$arg")
            ;;
        --sync|--upgrade|--remove|--database|--query|-S|-U|-R|-D|-Q)
            [[ -z $op ]] || die "multiple operations ('$op' and '$arg')"
            op="$arg"
            args+=("$arg")
            ;;
        --noconfirm|--needed|--noprogressbar|--asdeps|--asexplicit|--noscriptlet|--dbonly|--ask=*)
            args+=("$arg")
            ;;
        -*)
            die "refusing option '$arg'"
            ;;
        *)
            if [[ $op == --upgrade || $op == -U ]]; then
                is_pkg_file "$arg" || die "refusing non-package target '$arg'"
            fi
            args+=("$arg")
            ;;
    esac
done

[[ -n $op ]] || die "no pacman operation given"

exec "$PACMAN" "${args[@]}"
