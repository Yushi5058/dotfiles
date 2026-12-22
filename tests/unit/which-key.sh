#!/bin/bash
# Parser tests for dot_config/eww/scripts/executable_which-key.sh (no eww/sway needed).
# shellcheck disable=SC2034 # read by assert.sh's finish()
T_NAME="which-key"
# shellcheck source=tests/lib/assert.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/assert.sh"

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$REPO_ROOT/dot_config/eww/scripts/executable_which-key.sh"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Stub eww + swaymsg: captures arguments instead of touching the session.
mkdir -p "$WORK/bin" "$WORK/capture"
cat >"$WORK/bin/eww" <<'STUB'
#!/bin/sh
case "$1" in
    ping) exit 0 ;;
    update) printf '%s\n' "$2" "$3" >"$CAPTURE/update" ;;
    active-windows)
        printf 'bar: bar\n'
        [ -f "$CAPTURE/which-key-open" ] && printf 'which-key: which-key\n'
        ;;
    open)
        printf 'open %s\n' "$2" >>"$CAPTURE/calls"
        touch "$CAPTURE/which-key-open"
        ;;
    close)
        printf 'close %s\n' "$2" >>"$CAPTURE/calls"
        rm -f "$CAPTURE/which-key-open"
        ;;
esac
STUB
cat >"$WORK/bin/swaymsg" <<'STUB'
#!/bin/sh
if [ "$1" = "-t" ] && [ "$2" = "get_binding_state" ]; then
    printf '{"name":"%s"}\n' "${SWAY_MODE:-default}"
    exit 0
fi
printf '%s\n' "$*" >>"$CAPTURE/swaymsg"
STUB
chmod +x "$WORK/bin/eww" "$WORK/bin/swaymsg"

cat >"$WORK/sway.conf" <<'CONF'
set $mod Mod4
set $left h
set $down j
set $up k
set $right l
# wk: Leader menu
bindsym $mod+space mode "leader"; exec $wk show leader
# wk: Workspace 1
bindsym $mod+ampersand workspace 1
# wk: Dismiss notification
bindsym Control+space exec makoctl dismiss
bindsym Super_L exec false
# wk: Should not attach
# separator comment
bindsym $mod+minus workspace 6
mode "leader" {
    # wk: Focus left
    bindsym h focus left
    # wk: Terminal
    bindsym t exec ghostty
    # wk: Resize
    bindsym --no-warn r mode "resize"; exec hide
    bindsym Escape mode "default"
}
mode "resize" {
    # wk: Shrink width
    bindsym $left resize shrink width 10px
    # wk: Grow width
    bindsym $right resize grow width 10px
}
mode "ws" {
    # wk: Workspace 1
    bindsym ampersand workspace 1
    # wk: Move → 1
    bindsym Shift+ampersand move container to workspace number 1
}
mode "empty" {
    bindsym Escape mode "default"
}
CONF

run() {
    PATH="$WORK/bin:$PATH" CAPTURE="$WORK/capture" SWAY_CONFIG="$WORK/sway.conf" \
        SWAY_MODE="${SWAY_MODE:-default}" bash "$SCRIPT" "$@"
}

run show default
json="$(sed -n '2p' "$WORK/capture/update")"
json="${json#whichkey_rows=}"
assert_eq "$(sed -n '1p' "$WORK/capture/update")" "whichkey_title=Super" "default title"
assert_eq "$(jq -r '.[0][0].key' <<<"$json")" "Super+space" "root chord display"
assert_eq "$(jq -r '.[0][1].key' <<<"$json")" "Super+1" "root AZERTY chord display"
assert_eq "$(jq -r '.[0][2].key' <<<"$json")" "Ctrl+space" "control chord display"
assert_eq "$(jq -r '.[0][1].desc' <<<"$json")" "Workspace 1" "root description parsed"
assert_eq "$(jq -r '.[0] | length' <<<"$json")" "3" "unannotated root bind omitted"
assert_eq "$(jq -r '[.[][]] | map(select(.desc == "Should not attach")) | length' <<<"$json")" "0" "orphan label does not leak"

run show leader
title_line="$(sed -n '1p' "$WORK/capture/update")"
rows_line="$(sed -n '2p' "$WORK/capture/update")"
assert_eq "$title_line" "whichkey_title=Leader" "leader title"
json="${rows_line#whichkey_rows=}"
assert_eq "$(jq -r '.[0][0].key' <<<"$json")" "h" "key parsed"
assert_eq "$(jq -r '.[0][0].desc' <<<"$json")" "Focus left" "description parsed"
assert_eq "$(jq -r '.[0][1].key' <<<"$json")" "t" "second key"
assert_eq "$(jq -r '.[0][2].key' <<<"$json")" "r" "flag skipped in bindsym"
assert_eq "$(jq -r '.[0][2].group' <<<"$json")" "true" "mode target flagged as group"
assert_eq "$(jq -r '.[0] | length' <<<"$json")" "3" "unannotated binding omitted"
assert_eq "$(grep -c '^open which-key$' "$WORK/capture/calls")" "1" "window opened"

run show resize
json="$(sed -n '2p' "$WORK/capture/update")"
json="${json#whichkey_rows=}"
assert_eq "$(jq -r '.[0][0].key' <<<"$json")" "h" "sway variable expanded to key"
assert_eq "$(jq -r '.[0][1].key' <<<"$json")" "l" "right variable expanded"
assert_eq "$(sed -n '1p' "$WORK/capture/update")" "whichkey_title=Resize" "resize title"

run show ws
json="$(sed -n '2p' "$WORK/capture/update")"
json="${json#whichkey_rows=}"
assert_eq "$(jq -r '.[0][0].key' <<<"$json")" "1" "AZERTY ampersand displays as 1"
assert_eq "$(jq -r '.[0][1].key' <<<"$json")" "⇧1" "shifted ampersand displays as ⇧1"

run show empty
assert_eq "$(sed -n '2p' "$WORK/capture/update")" "whichkey_rows=[]" "empty mode yields empty rows"

run hide
assert_eq "$(tail -n 1 "$WORK/capture/calls")" "close which-key" "hide closes window"

run run 'focus left'
assert_eq "$(grep -c '^mode default$' "$WORK/capture/swaymsg")" "1" "run resets mode"
assert_eq "$(tail -n 1 "$WORK/capture/swaymsg")" "focus left" "run executes command"

before="$(grep -c '^close which-key$' "$WORK/capture/calls")"
SWAY_MODE=default run release
after="$(grep -c '^close which-key$' "$WORK/capture/calls")"
assert_eq "$after" "$((before + 1))" "release hides popup in default mode"
SWAY_MODE=leader run release
assert_eq "$(grep -c '^close which-key$' "$WORK/capture/calls")" "$after" "release keeps popup in a mode"

finish
