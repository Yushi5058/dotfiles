#!/bin/bash
# Unit tests for tests/install-chezmoi-ci.sh — the parts that need no network.
#
# The download path is covered by CI itself (every run installs chezmoi); what
# is worth pinning down here is the refusal behaviour, because falling back to
# an unpinned binary would defeat the point of the pinned digests.
T_NAME="install-chezmoi-ci"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/tests/install-chezmoi-ci.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "  -- unsupported architecture is refused"
mkdir -p "$WORK/bin"
cat >"$WORK/bin/uname" <<'EOF'
#!/bin/sh
echo riscv64
EOF
chmod +x "$WORK/bin/uname"

rc=0
out=$(PATH="$WORK/bin:$PATH" bash "$SCRIPT" "$WORK/dest" 2>&1) || rc=$?
assert_eq "$rc" "1" "exits 1 on riscv64"
case "$out" in
    *"unsupported architecture"*) ok "explains the refusal" ;;
    *) bad "explains the refusal (got: $out)" ;;
esac
assert_missing "$WORK/dest/chezmoi" "installs nothing"

echo "  -- pinned digests are 64 hex characters"
# A malformed digest would make sha256sum fail only after the download; catch a
# typo here instead.
digests=$(grep -oE '[0-9a-f]{64}' "$SCRIPT" | sort -u)
count=$(printf '%s\n' "$digests" | grep -c . || true)
assert_eq "$count" "2" "two pinned digests (amd64 + arm64)"

finish
