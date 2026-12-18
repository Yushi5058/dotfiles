#!/bin/bash
# Validates the agent skills shipped from this repo.
#
# A skill is only loaded by an agent when its frontmatter parses and its
# description tells the agent when to use it — a malformed or vague SKILL.md
# fails silently, which is the exact class of mistake this test catches.
# shellcheck disable=SC2034 # read by assert.sh's finish()
T_NAME="agent-skills"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SKILLS_DIR="$REPO_ROOT/dot_config/opencode/skills"

echo "  -- skill set"
if [[ ! -d "$SKILLS_DIR" ]]; then
    bad "$SKILLS_DIR missing"
    finish
    exit 1
fi
shopt -s nullglob
dirs=("$SKILLS_DIR"/*/)
shopt -u nullglob
if (( ${#dirs[@]} == 0 )); then
    bad "no skills found in dot_config/opencode/skills/"
fi
ok "${#dirs[@]} skills present"

for d in "${dirs[@]}"; do
    name="$(basename "$d")"
    file="$d/SKILL.md"
    echo "  -- $name"

    assert_exists "$file" "$name: SKILL.md exists"
    [[ -f "$file" ]] || continue

    [[ "$(head -1 "$file")" == "---" ]] || bad "$name: frontmatter opens with ---"
    if awk 'NR==1{next} /^---$/{found=1; exit} END{exit !found}' "$file"; then
        ok "$name: frontmatter closes with ---"
    else
        bad "$name: frontmatter has no closing ---"
    fi

    fm_name="$(awk 'NR==1 && $0=="---"{infm=1; next} infm && $0=="---"{exit} infm && /^name:/{sub(/^name:[[:space:]]*/,""); print; exit}' "$file")"
    assert_eq "$fm_name" "$name" "$name: frontmatter name matches directory"

    # description may be a multi-line YAML block; fold it so length/trigger
    # checks see the whole text.
    fm_desc="$(awk '
        NR==1 && $0=="---" { infm=1; next }
        infm && $0=="---" { exit }
        infm && /^description:/ { sub(/^description:[[:space:]]*/, ""); d=$0; ind=1; next }
        infm && ind && /^[[:space:]]+[^:]+$/ { gsub(/^[[:space:]]+/, ""); d=d" "$0; next }
        ind { exit }
        END { print d }
    ' "$file")"
    if [[ ${#fm_desc} -ge 80 ]]; then
        ok "$name: description present (${#fm_desc} chars)"
    else
        bad "$name: description too short to guide selection (${#fm_desc} chars)"
    fi
    case "$fm_desc" in
        *"Use when"*) ok "$name: description says when to use it" ;;
        *) bad "$name: description lacks a 'Use when …' trigger" ;;
    esac

    sections=$(grep -c '^## ' "$file" || true)
    if (( sections >= 2 )); then
        ok "$name: $sections sections"
    else
        bad "$name: needs at least two '## ' sections"
    fi

    # The recipes in the secrets skill use bare prefixes/character classes
    # ("ghp_", "[0-9a-f]{32,}"), which cannot match these length-qualified
    # patterns — so a real token, even on a recipe line, still trips the scan.
    scan_out="$(grep -E '(ghp_[A-Za-z0-9]{20,}|gho_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{20,}|AKIA[0-9A-Z]{16}|BEGIN [A-Z ]*PRIVATE KEY|[0-9a-fA-F]{32,})' "$file" || true)"
    if [[ -n "$scan_out" ]]; then
        bad "$name: looks like it contains a credential"
    else
        ok "$name: no credential-shaped strings"
    fi
done

echo "  -- project facts are not duplicated into skills"
# Facts belong in AGENTS.md/docs; skills should point at them.
if grep -q 'AGENTS.md' "$SKILLS_DIR/chezmoi-workflow/SKILL.md"; then
    ok "chezmoi-workflow references AGENTS.md"
else
    bad "chezmoi-workflow references AGENTS.md"
fi
if grep -q 'docs/testing.md' "$SKILLS_DIR/dual-host-pr/SKILL.md"; then
    ok "dual-host-pr references docs/testing.md"
else
    bad "dual-host-pr references docs/testing.md"
fi

finish
