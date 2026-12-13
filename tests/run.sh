#!/bin/bash
# Dotfiles test suite. Single entry point for local runs and both CI
# workflows (`.forgejo/workflows/ci.yml` for Codeberg, `.github/workflows/`
# for the GitHub mirror).
#
# Checks, in order:
#   1. bash syntax   — every script in scripts/
#   2. shellcheck    — scripts/ at -S warning (skipped if not installed)
#   3. templates     — render every .chezmoiscripts/*.tmpl with chezmoi, then
#                      bash -n the result (what actually reaches the system)
#   4. systemd units — systemd-analyze verify on stub-rewritten copies
#   5. lua syntax    — luac -p on every nvim lua file
#   6. unit tests    — tests/unit/*.sh
#
# Optional tools are skipped with a notice instead of failing, so the suite is
# useful on a bare checkout; CI installs them and therefore does not skip.
#
# Deliberately no `-e`: a harness must run every check and report the full
# picture, so failures are collected in $FAIL instead of aborting the run.
set -uo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO_ROOT" || exit 1

FAIL=0
SKIP=()
FAILED=()

section() { printf '\n== %s\n' "$*"; }
pass() { printf '  ok   %s\n' "$*"; }
fail() {
    printf '  FAIL %s\n' "$*"
    FAIL=$((FAIL + 1))
    FAILED+=("$*")
}
skip() {
    printf '  skip %s\n' "$*"
    SKIP+=("$*")
}

WORK="$(mktemp -d)"
trap '[[ -n "${WORK:-}" && -d "$WORK" ]] && rm -rf "$WORK"' EXIT

# --- 1. bash syntax ---------------------------------------------------------
section "bash syntax"
shopt -s nullglob
scripts=(scripts/*.sh)
test_scripts=(tests/*.sh tests/lib/*.sh tests/unit/*.sh)
shopt -u nullglob
if (( ${#scripts[@]} == 0 )); then
    fail "no scripts found in scripts/"
fi
for f in "${scripts[@]}" "${test_scripts[@]}"; do
    if out=$(bash -n "$f" 2>&1); then
        pass "$f"
    else
        fail "$f: $out"
    fi
done

# --- 2. shellcheck ----------------------------------------------------------
section "shellcheck"
if ! command -v shellcheck >/dev/null 2>&1; then
    skip "shellcheck not installed (pacman -S shellcheck)"
else
    for f in "${scripts[@]}" "${test_scripts[@]}"; do
        if out=$(shellcheck -S warning -x -f gcc "$f" 2>&1); then
            pass "$f"
        else
            fail "$f"
            printf '%s\n' "$out" | sed 's/^/       /'
        fi
    done
fi

# --- 3. chezmoi templates ---------------------------------------------------
section "chezmoi templates"
if ! command -v chezmoi >/dev/null 2>&1; then
    skip "chezmoi not installed"
else
    # Render from a copy without .git: a dangling .git/hooks/* symlink (this repo
    # links pre-push out of ~/.config/git/templates) makes chezmoi stat() a
    # missing file and abort, which is exactly what a CI container sees.
    src="$WORK/src"
    mkdir -p "$src"
    tar -C "$REPO_ROOT" --exclude=./.git -cf - . | tar -C "$src" -xf -
    data="$WORK/chezmoi.toml"
    cat >"$data" <<'EOF'
[data]
email = "ci@example.invalid"
name = "CI Test"
gpg_key = "DEADBEEF"
primary_output = "eDP-1"
secondary_output = "HDMI-A-1"
EOF
    shopt -s nullglob
    tmpls=(.chezmoiscripts/*.tmpl)
    shopt -u nullglob
    if (( ${#tmpls[@]} == 0 )); then
        fail "no templates found in .chezmoiscripts/"
    fi
    for f in "${tmpls[@]}"; do
        rendered="$WORK/$(basename "$f" .tmpl)"
        if ! out=$(cd "$src" && chezmoi --config "$data" --source "$src" execute-template --file "$f" 2>&1); then
            fail "render $f"
            printf '%s\n' "$out" | sed 's/^/       /'
            continue
        fi
        printf '%s\n' "$out" >"$rendered"
        if ! out=$(bash -n "$rendered" 2>&1); then
            fail "syntax of rendered $f"
            printf '%s\n' "$out" | sed 's/^/       /'
            continue
        fi
        pass "$f"
        # Lint the rendered script too: the raw .tmpl trips SC1083 on chezmoi's
        # {{ }} braces, which never reach the installed script.
        if command -v shellcheck >/dev/null 2>&1; then
            if out=$(shellcheck -S warning -x -f gcc "$rendered" 2>&1); then
                pass "shellcheck $(basename "$f")"
            else
                fail "shellcheck $(basename "$f")"
                printf '%s\n' "$out" | sed 's/^/       /'
            fi
        fi
    done
fi

# --- 4. systemd units ------------------------------------------------------
section "systemd units"
if ! command -v systemd-analyze >/dev/null 2>&1; then
    skip "systemd-analyze not installed"
else
    units="$WORK/units"
    mkdir -p "$units"
    shopt -s nullglob
    unit_files=(scripts/systemd/*.service scripts/systemd/*.timer)
    shopt -u nullglob
    if (( ${#unit_files[@]} == 0 )); then
        fail "no units found in scripts/systemd/"
    fi
    for f in "${unit_files[@]}"; do
        # Copy with the ExecStart executable rewritten to a stub in $units: the
        # installed helper paths (e.g. /usr/local/bin/weekly-upgrade) do not
        # exist in a checkout or a fresh container, and verify would report them
        # missing. awk (not sed) because the stub path is substituted into a
        # replacement string; only the leading token is replaced, so arguments
        # and prefix characters survive into the copy.
        # Single-line ExecStart only: no unit in scripts/systemd/ uses `\`
        # continuations, and a continued ExecStart would need the next line
        # folded in before the rewrite.
        awk -v stub="$units/$(basename "$f" .${f##*.})" '
            /^ExecStart=/ { rest = substr($0, 11); prefix = ""
                            sub(/^[ \t]+/, "", rest)
                            while (rest ~ /^[-@:+!]/) { prefix = prefix substr(rest, 1, 1); rest = substr(rest, 2) }
                            match(rest, /^[^ ]+/)
                            if (substr(rest, 1, 1) == "/") {
                                rest = stub substr(rest, RLENGTH + 1)
                            }
                            print "ExecStart=" prefix rest; next }
            { print }' "$f" >"$units/$(basename "$f")"
        # Create a stub for every ExecStart target so verify sees an executable.
        while IFS= read -r exec_line; do
            target="${exec_line#ExecStart=}"
            target="${target%% *}"
            # Drop systemd's ExecStart prefix characters (- @ : + !) so the
            # stub is created for the real path.
            target="${target##[-@:+!]}"
            [[ -e "$target" ]] || install -m755 /dev/null "$target"
        done < <(grep -E '^ExecStart=' "$units/$(basename "$f")" || true)
    done
    rc=0
    out=$(systemd-analyze verify --man=no "$units"/*.service "$units"/*.timer 2>&1) || rc=$?
    # verify also reports on the units it pulls in from the host (and exits 0
    # even for unknown keys), so only diagnostics naming our own copies count.
    # Anything else is somebody else's unit — a runner's, not this repo's.
    ours=$(printf '%s\n' "$out" | grep -F "$units/" || true)
    foreign=$(printf '%s\n' "$out" | grep -vF "$units/" | grep -c . || true)
    if (( rc != 0 )) || [[ -n "$ours" ]]; then
        fail "systemd-analyze verify reported diagnostics"
        printf '%s\n' "$out" | sed 's/^/       /'
    elif (( foreign > 0 )); then
        pass "$(basename "$units")/*.{service,timer} (ignored $foreign host-unit diagnostic(s))"
    else
        pass "$(basename "$units")/*.{service,timer}"
    fi
fi

# --- 5. lua syntax ---------------------------------------------------------
section "lua syntax"
luac_bin=""
for candidate in luac5.1 luac5.4 luac luajit lua5.1 lua; do
    if command -v "$candidate" >/dev/null 2>&1; then
        luac_bin="$candidate"
        break
    fi
done
if [[ -z "$luac_bin" ]]; then
    skip "no lua compiler (luac5.1) installed"
else
    printf '  info lua checker: %s\n' "$luac_bin"
    # globstar is required: without it `**` matches a single level only and
    # nested plugin files would silently go unchecked.
    shopt -s nullglob globstar
    lua_files=(dot_config/nvim/lua/**/*.lua)
    shopt -u nullglob globstar
    if (( ${#lua_files[@]} == 0 )); then
        fail "no lua files found under dot_config/nvim/lua/"
    fi
    pc=0
    for f in "${lua_files[@]}"; do
        case "$luac_bin" in
            luac*)
                out=$("$luac_bin" -p "$f" 2>&1) || {
                    fail "$f"
                    printf '%s\n' "$out" | sed 's/^/       /'
                    continue
                }
                ;;
            *)
                # Interpreters (luajit/lua) have no -p: compile and discard.
                out=$("$luac_bin" -e 'assert(loadfile(arg[1]))' "$f" 2>&1) || {
                    fail "$f"
                    printf '%s\n' "$out" | sed 's/^/       /'
                    continue
                }
                ;;
        esac
        pc=$((pc + 1))
    done
    if (( pc == ${#lua_files[@]} )); then
        pass "${#lua_files[@]} lua files parse"
    fi
fi

# --- 6. unit tests ---------------------------------------------------------
section "unit tests"
shopt -s nullglob
unit_tests=(tests/unit/*.sh)
shopt -u nullglob
if (( ${#unit_tests[@]} == 0 )); then
    fail "no unit tests found in tests/unit/"
fi
for f in "${unit_tests[@]}"; do
    printf '  -- %s\n' "$(basename "$f")"
    if ! out=$(bash "$f" 2>&1); then
        fail "$(basename "$f")"
        printf '%s\n' "$out" | sed 's/^/       /'
    else
        printf '%s\n' "$out" | sed 's/^/     /'
        pass "$(basename "$f")"
    fi
done

# --- summary ---------------------------------------------------------------
printf '\n== summary\n'
if (( ${#SKIP[@]} > 0 )); then
    printf '  skipped:\n'
    printf '    - %s\n' "${SKIP[@]}"
fi
if (( FAIL > 0 )); then
    printf '  %d check(s) failed:\n' "$FAIL"
    printf '    - %s\n' "${FAILED[@]}"
    exit 1
fi
printf '  all checks passed\n'
