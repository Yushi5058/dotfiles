#!/bin/bash
# Minimal assertion helpers for the dotfiles test suite. No test framework on
# purpose: the repo has no package manager of its own, and CI images differ, so
# every test file is plain bash sourcing this file.
#
# Each test file sets T_NAME and calls finish() at the end; the harness in
# tests/run.sh aggregates the exit status.

# `set -uo pipefail` (no -e: a test file must be able to assert on non-zero
# exits) is applied to the sourcing file on purpose — every test file wants it.
set -uo pipefail

PASS=0
FAIL=0
FAILED=()

ok() {
    PASS=$((PASS + 1))
    printf '    ok   %s\n' "$1"
}

bad() {
    FAIL=$((FAIL + 1))
    FAILED+=("$1")
    printf '    FAIL %s\n' "$1"
}

assert_eq() {
    if [[ "$1" == "$2" ]]; then
        ok "$3"
    else
        bad "$3 (want '$2', got '$1')"
    fi
}

assert_exists() {
    if [[ -e "$1" ]]; then ok "$2"; else bad "$2 ($1 missing)"; fi
}

assert_missing() {
    if [[ ! -e "$1" ]]; then ok "$2"; else bad "$2 ($1 still present)"; fi
}

# finish — print the per-file summary and exit non-zero on any failure.
finish() {
    printf '    %s: %d passed, %d failed\n' "${T_NAME:-test}" "$PASS" "$FAIL"
    if (( FAIL > 0 )); then
        printf '    failures:\n'
        printf '      - %s\n' "${FAILED[@]}"
        return 1
    fi
    return 0
}
