#!/bin/bash
# Guards on the self-hosted Forgejo runner configuration.
#
# The point of these assertions is the token seam: a literal `token:` line in
# the config is exactly the mistake that is easy to re-introduce by pasting a
# credential out of the web UI, and it silently works until the file leaks.
# shellcheck disable=SC2034 # consumed by assert.sh's finish()
T_NAME="forgejo-runner-config"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CFG="$REPO_ROOT/dot_config/forgejo-runner/config.yml.tmpl"
UNIT="$REPO_ROOT/dot_config/systemd/user/forgejo-runner.service"
IGNORE="$REPO_ROOT/.chezmoiignore"

echo "  -- token never sits in the config"
assert_exists "$CFG" "template present"
# Any literal assignment counts, whatever the token's charset or quoting.
if grep -qE '^[[:space:]]*token:[[:space:]]*[^#[:space:]]' "$CFG"; then
    bad "config has a literal token value"
else
    ok "config has no literal token value"
fi
if grep -qE '^[[:space:]]*token_url:[[:space:]]*file:\$CREDENTIALS_DIRECTORY/token\.txt' "$CFG"; then
    ok "config reads the token from \$CREDENTIALS_DIRECTORY"
else
    bad "config reads the token from \$CREDENTIALS_DIRECTORY"
fi

echo "  -- unit feeds that credential"
assert_exists "$UNIT" "unit present"
if grep -q '^LoadCredential=token.txt:%h/.config/forgejo-runner/token.txt$' "$UNIT"; then
    ok "unit loads token.txt as a credential"
else
    bad "unit loads token.txt as a credential"
fi
if grep -q '^ExecStart=.*forgejo-runner daemon.*--config' "$UNIT"; then
    ok "unit runs the daemon with an explicit config"
else
    bad "unit runs the daemon with an explicit config"
fi

echo "  -- token file stays out of chezmoi"
if grep -qx 'dot_config/forgejo-runner/token.txt' "$IGNORE"; then
    ok "token.txt is in .chezmoiignore"
else
    bad "token.txt is in .chezmoiignore"
fi

echo "  -- packaging and ordering"
if grep -qx 'forgejo-runner' "$REPO_ROOT/dot_config/packages/base.txt"; then
    ok "forgejo-runner is in base.txt"
else
    bad "forgejo-runner is in base.txt"
fi
if grep -qE '^After=.*podman\.socket' "$UNIT" && grep -qE '^Wants=.*podman\.socket' "$UNIT"; then
    ok "unit starts with podman.socket"
else
    bad "unit starts with podman.socket"
fi

echo "  -- workflow labels match the runner labels"
WF="$REPO_ROOT/.forgejo/workflows/ci.yml"
assert_exists "$WF" "forgejo workflow present"
if grep -qE '^[[:space:]]+runs-on: docker$' "$WF"; then
    ok "workflow asks for the docker label"
else
    bad "workflow asks for the docker label"
fi
if grep -q 'docker:docker://' "$CFG"; then
    ok "runner declares a docker label"
else
    bad "runner declares a docker label"
fi

echo "  -- template renders to a usable config"
if ! command -v chezmoi >/dev/null 2>&1; then
    ok "chezmoi not installed - render check skipped"
else
    rendered="$(mktemp)"
    # shellcheck disable=SC2064
    trap "rm -f '$rendered'" EXIT
    if chezmoi execute-template --file "$CFG" >"$rendered" 2>/dev/null; then
        ok "renders without template errors"
    else
        bad "renders without template errors"
    fi
    if grep -qE '^[[:space:]]*token:' "$rendered"; then
        bad "rendered config has no literal token"
    else
        ok "rendered config has no literal token"
    fi
    if grep -qE '^[[:space:]]*file:[[:space:]]*/' "$rendered"; then
        ok "runner state file is an absolute path"
    else
        bad "runner state file is an absolute path"
    fi
    if grep -qE '^[[:space:]]*docker_host:[[:space:]]*"unix:///run/user/[0-9]+/podman/podman.sock"' "$rendered"; then
        ok "docker_host points at the rootless podman socket"
    else
        bad "docker_host points at the rootless podman socket"
    fi
    if grep -qE '^[[:space:]]*uuid:[[:space:]]*[0-9a-f-]{36}' "$rendered"; then
        ok "uuid survives rendering"
    else
        bad "uuid survives rendering"
    fi
fi

finish
