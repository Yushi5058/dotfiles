#!/bin/bash
# Unit tests for dot_local/bin/executable_git-mirror-setup.
#
# Every case runs against a throwaway repo in $WORK, so no remote is contacted
# and no real checkout is rewritten. The regression under test: an AUR PKGBUILD
# clone (https://aur.archlinux.org/<pkg>.git, no owner segment) used to be
# rewritten to codeberg.org:<cb_owner>/<pkg>, a repository that does not exist,
# which broke paru's update path for AUR packages.
T_NAME="git-mirror-setup"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/dot_local/bin/executable_git-mirror-setup"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Fresh `git init` with a short name, no commit: `git remote get-url` and the
# unborn branch are all the script needs.
mkrepo() {
    local dir="$WORK/$1"
    git init -q "$dir" 2>/dev/null
    printf '%s\n' "$dir"
}

run_setup() {
    bash "$SCRIPT" --repo "$1" 2>&1
}

origin_url() { git -C "$1" remote get-url origin 2>/dev/null; }
has_remote() { git -C "$1" remote get-url "$2" >/dev/null 2>&1; }
contains() { [[ $1 == *"$2"* ]]; }

# --- AUR PKGBUILD clone: untouched --------------------------------------
d=$(mkrepo aur)
git -C "$d" remote add origin https://aur.archlinux.org/magnitude-desktop.git
out=$(run_setup "$d")
assert_eq "$(origin_url "$d")" "https://aur.archlinux.org/magnitude-desktop.git" \
    "AUR clone keeps its origin"
assert_missing_remote=$(has_remote "$d" github && echo present || echo missing)
assert_eq "$assert_missing_remote" "missing" "AUR clone gets no github mirror remote"
assert_eq "$(contains "$out" 'is not a mirror host' && echo yes || echo no)" "yes" \
    "AUR clone reports the non-mirror host"

# --- non-mirror host with an owner/repo path: untouched ------------------
d=$(mkrepo upstream)
git -C "$d" remote add origin https://gitlab.com/someone/thing.git
out=$(run_setup "$d")
assert_eq "$(origin_url "$d")" "https://gitlab.com/someone/thing.git" \
    "non-mirror host keeps its origin"
assert_eq "$(contains "$out" 'is not a mirror host' && echo yes || echo no)" "yes" \
    "non-mirror host is reported"

# --- GitHub repo owned by someone else: untouched ------------------------
d=$(mkrepo foreign)
git -C "$d" remote add origin git@github.com:torvalds/linux.git
out=$(run_setup "$d")
assert_eq "$(origin_url "$d")" "git@github.com:torvalds/linux.git" \
    "foreign GitHub repo keeps its origin"
assert_eq "$(contains "$out" 'not mirroring' && echo yes || echo no)" "yes" \
    "foreign owner is reported"

# --- own Codeberg repo: origin kept, both push URLs, github remote -------
d=$(mkrepo mine)
git -C "$d" remote add origin git@codeberg.org:yushi_61/scratchpad.git
run_setup "$d" >/dev/null
assert_eq "$(origin_url "$d")" "git@codeberg.org:yushi_61/scratchpad.git" \
    "own Codeberg repo keeps its origin"
pushurls=$(git -C "$d" config --get-all remote.origin.pushurl | paste -sd, -)
assert_eq "$pushurls" "git@codeberg.org:yushi_61/scratchpad.git,git@github.com:Yushi5058/scratchpad.git" \
    "own Codeberg repo pushes to both hosts"
assert_eq "$(has_remote "$d" github && echo yes || echo no)" "yes" \
    "own Codeberg repo gets a github remote"

# --- repo with no remote at all: wired from the directory name -----------
d=$(mkrepo freshstart)
run_setup "$d" >/dev/null
assert_eq "$(origin_url "$d")" "git@codeberg.org:yushi_61/freshstart.git" \
    "remote-less repo gets an origin from its directory name"

# --- mirror.skip kill-switch --------------------------------------------
d=$(mkrepo skipped)
git -C "$d" remote add origin https://aur.archlinux.org/somepkg.git
git -C "$d" config mirror.skip true
out=$(run_setup "$d")
assert_eq "$(origin_url "$d")" "https://aur.archlinux.org/somepkg.git" \
    "mirror.skip leaves the remote alone"
assert_eq "$(contains "$out" 'mirror.skip is set' && echo yes || echo no)" "yes" \
    "mirror.skip is reported"

finish
